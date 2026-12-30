import Toybox.Activity;
import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// The data field. compute() runs once per second and does all the work in a
// fixed order, each step bounded: (1) radio upkeep, (2) drain at most
// RR_SLOTS beats from the queue into the engine, (3) the engine's tick (one
// phase of the DFA, never more), (4) refresh what onUpdate() shows, (5) write
// the FIT fields. onUpdate() only draws FieldState. Neither ever throws into
// the activity.
class Alpha1Field extends WatchUi.DataField {
    private const SPARK_EVERY_S = 5;
    private const SESSION_EVERY_S = 5;
    // How often the activity profile is looked at (bike set or pace).
    private const PROFILE_EVERY_S = 30;

    private var _cfg as SettingsData;
    private var _queue as RrQueue = new RrQueue();
    private var _engine as Alpha1Engine = new Alpha1Engine();
    private var _sensors as SensorManager;
    private var _fit as FitFields;
    private var _feed as VerdictFeed = new VerdictFeed();
    private var _st as FieldState = new FieldState();
    private var _layoutCache as Layouts.LayoutCache? = null;
    private var _bike as BikeMetrics = new BikeMetrics();
    private var _readiness as WarmupReadiness = new WarmupReadiness();

    private var _seconds as Number = 0;
    private var _started as Boolean = false;
    private var _errors as Number = 0;

    // The beats and holes of the queue go to the engine through BeatFeed
    // (SPEC 1, 4.6.1). A silence of more than GAP_MS only hides the value
    // (_stale): the engine is told when the beat comes back, or hard after
    // G_SOFT_MS without beats.
    private var _beats as BeatFeed;
    private var _stale as Boolean = false;

    // Session statistics (only while the activity timer runs).
    private var _timerSec as Number = 0;
    private var _validSec as Number = 0;
    private var _belowVt1Sec as Number = 0;
    private var _belowVt2Sec as Number = 0;
    private var _alphaSum as Float = 0.0f;

    // Trend over recent valid evaluations.
    private var _trendBuf as Array<Float> =
        new [Limits.TREND_N] as Array<Float>;
    private var _trendHead as Number = 0;
    private var _trendCount as Number = 0;
    private var _lastEvalCount as Number = 0;

    // Clean lap statistics (first LAP_SETTLE_S discarded to prevent carryover).
    private var _lapSec as Number = 0;
    private var _lapCount as Number = 0;
    private var _lapSum as Float = 0.0f;
    private var _lapEndBuf as Array<Float> =
        new [Limits.LAP_END_N] as Array<Float>;
    private var _lapEndHead as Number = 0;
    private var _lapEndCount as Number = 0;
    private var _lastElapsedDist as Float = 0.0f;
    private var _lastTimerMs as Number = 0;
    private var _lapStartDist as Float = 0.0f;
    private var _lapStartMs as Number = 0;

    // Haptic zone alert hysteresis.
    private var _vt1BelowRun as Number = 0;
    private var _vt2BelowRun as Number = 0;
    private var _vt1Armed as Boolean = true;
    private var _vt2Armed as Boolean = true;
    private var _lastAlertSec as Number = -1000;
    private var _firstBeatSec as Number = -1;
    private var _everCadence as Boolean = false;

    // Cached device units, precomputed static bike labels, and slow-changing
    // formatted UI strings so 1 Hz ticks only format values that changed.
    private var _isStatutePace as Boolean = false;
    private var _lblPower as String = "";
    private var _lblLapWatt as String = "";
    private var _lblSpeedUnit as String = "";
    private var _lblLapSpeed as String = "";
    private var _lblLapAlpha as String = "";
    private var _lblAlphaAvg as String = "";
    private var _lblArtPct as String = "";
    private var _lblBatPct as String = "";

    private var _cAlphaValid as Boolean = false;
    private var _cAlphaVal as Float = -999.0f;
    private var _cArtShow as Boolean = false;
    private var _cArtPct as Float = -1.0f;
    private var _cArtBikeVal as String = "--";
    private var _cBat as Number = -2;
    private var _cBatBikeVal as String = "--";
    private var _cLapCount as Number = -1;
    private var _cLapAlphaVal as String = "--";
    private var _cAlphaAvgVal as String = "--";

    public function initialize(fit as FitFields?) {
        DataField.initialize();
        for (var i = 0; i < Limits.TREND_N; i += 1) {
            _trendBuf[i] = 0.0f;
        }
        for (var i = 0; i < Limits.LAP_END_N; i += 1) {
            _lapEndBuf[i] = 0.0f;
        }
        _cfg = Settings.load();
        _sensors = new SensorManager(_queue, _cfg);
        _fit = (fit != null) ? fit
            : new FitFields(self, _cfg.writeFitRr, _cfg.fitInvalid);
        _beats = new BeatFeed(_queue, _engine);
        loadStrings();
        applyConfig();
        initDebug();
    }

    // Stops the radios and breaks the manager <-> receiver cycles.
    public function dispose() as Void {
        _sensors.dispose();
    }

    public function onSettingsChanged() as Void {
        var old = _cfg;
        _cfg = Settings.load();
        applyConfig();
        if (_started && (old.sensorMode != _cfg.sensorMode
                || old.antSelect != _cfg.antSelect
                || old.antDeviceId != _cfg.antDeviceId
                || old.bleSelect != _cfg.bleSelect)) {
            startSensors();
        }
    }

    // New activity on the same field: start the statistics and the window
    // again. The strap connection stays.
    public function onTimerReset() as Void {
        _engine.reset();
        _bike.reset();
        _readiness.commitOnFinish();
        _readiness.reset();
        _queue.clear();
        _fit.clearStage();
        _feed.reset();
        _fit.writeSession(0.0f, 0, 0, 0.0f, Limits.FIT_NONE, Limits.FIT_NONE);
        _fit.writeLap(Limits.FIT_NONE, Limits.FIT_NONE);
        _st.clearSpark();
        _st.trend = -2;
        _st.alphaText = "--";
        _st.artifactText = "";
        _st.batteryText = "";
        _st.lapText = "";
        _st.lapAlpha1 = -1.0f;
        _st.alphaAvg = -1.0f;
        _cAlphaValid = false;
        _cAlphaVal = -999.0f;
        _cArtShow = false;
        _cArtPct = -1.0f;
        _cArtBikeVal = "--";
        _cBat = -2;
        _cBatBikeVal = "--";
        _cLapCount = 0;
        _cLapAlphaVal = "--";
        _cAlphaAvgVal = "--";
        _firstBeatSec = -1;
        _st.valid = false;
        _st.transitional = false;
        _st.statusText = _st.sSearching;
        _st.updateZoneLabels();
        _st.row2RightText = "";
        _st.row2RightColor = 0;
        _st.hrText = "--";
        _st.hrNumeric = false;
        _st.hrBpmText = "-- " + _st.sUnitBpm;
        _st.paceText = "--:--";
        _st.paceNumeric = false;
        _st.paceFullText = "--:--";
        _st.wText = "--";
        _st.wNumeric = false;
        _st.hasPower = false;
        for (var i = 0; i < _st.bikeCardVals.size(); i += 1) {
            _st.bikeCardVals[i] = "--";
            _st.bikeCardColors[i] = 3;
            _st.bikeCardNumeric[i] = false;
        }
        _beats.reset();
        _stale = false;
        _timerSec = 0;
        _validSec = 0;
        _belowVt1Sec = 0;
        _belowVt2Sec = 0;
        _alphaSum = 0.0f;
        _trendHead = 0;
        _trendCount = 0;
        _lastEvalCount = 0;
        _lapSec = 0;
        _lapCount = 0;
        _lapSum = 0.0f;
        _lapEndHead = 0;
        _lapEndCount = 0;
        _lastElapsedDist = 0.0f;
        _lastTimerMs = 0;
        _lapStartDist = 0.0f;
        _lapStartMs = 0;
        _vt1BelowRun = 0;
        _vt2BelowRun = 0;
        _vt1Armed = true;
        _vt2Armed = true;
        _lastAlertSec = -1000;
        _everCadence = false;
    }

    // A timed workout step can end without a timer lap notification.
    // Both events may arrive together; resetting twice adds no samples.
    public function onWorkoutStepComplete() as Void {
        onTimerLap();
    }

    public function onTimerLap() as Void {
        try {
            _lapSec = 0;
            _lapCount = 0;
            _lapSum = 0.0f;
            _lapEndHead = 0;
            _lapEndCount = 0;
            _bike.lapReset();
            _lapStartDist = _lastElapsedDist;
            _lapStartMs = _lastTimerMs;
            _cLapCount = 0;
            _cLapAlphaVal = "--";
            _st.lapAlpha1 = -1.0f;
            _st.lapText = "";
            _st.bikeCardVals[2] = "--";
            _st.bikeCardColors[2] = 3;
            _st.bikeCardNumeric[2] = false;
            _st.bikeCardVals[3] = "--";
            _st.bikeCardColors[3] = 3;
            _st.bikeCardNumeric[3] = false;
            _fit.writeLap(Limits.FIT_NONE, Limits.FIT_NONE);
        } catch (ex) {
        }
    }

    (:debug)
    public function checkWorkoutReset() as Boolean {
        _lapSec = 180;
        _lapCount = 1;
        _lapSum = 0.6f;
        _lapEndCount = 3;
        _bike.lapAddPower(300);
        _lastTimerMs = 180000;
        _lastElapsedDist = 1500.0f;
        onWorkoutStepComplete();
        if (_lapSec != 0 || _lapCount != 0 || _lapSum != 0.0f
                || _lapEndCount != 0 || _bike.lapPowerSeconds() != 0
                || _lapStartMs != 180000 || _lapStartDist != 1500.0f) {
            return false;
        }
        _lapSec = 45;
        _bike.lapAddPower(100);
        onWorkoutStepComplete();
        onTimerLap();
        _bike.lapAddPower(250);
        return _lapSec == 0 && _bike.lapPower() == 250.0f;
    }

    public function onTimerStop() as Void {
        try {
            _feed.markBreak();
            flushSession();
        } catch (ex) {
        }
    }

    public function onTimerPause() as Void {
        try {
            _feed.markBreak();
        } catch (ex) {
        }
    }

    private function loadStrings() as Void {
        var s = _st;
        s.sBattery = WatchUi.loadResource(Rez.Strings.LabelBattery) as String;
        s.sArtifacts = WatchUi.loadResource(Rez.Strings.LabelArtifacts)
            as String;
        s.sLap = WatchUi.loadResource(Rez.Strings.LabelLap) as String;
        s.sZoneAer = WatchUi.loadResource(Rez.Strings.ZoneAerobic) as String;
        s.sZoneTrn = WatchUi.loadResource(Rez.Strings.ZoneTransition) as String;
        s.sZoneAna = WatchUi.loadResource(Rez.Strings.ZoneAnaerobic) as String;
        s.sSearching = WatchUi.loadResource(Rez.Strings.StatusSearching)
            as String;
        s.sNoRr = WatchUi.loadResource(Rez.Strings.StatusNoRr) as String;
        s.sWarmup = WatchUi.loadResource(Rez.Strings.StatusWarmup) as String;
        s.sSignal = WatchUi.loadResource(Rez.Strings.StatusSignal) as String;
        s.sArtifactsHigh = WatchUi.loadResource(Rez.Strings.StatusArtifacts)
            as String;
        s.sEctopic = WatchUi.loadResource(Rez.Strings.StatusEctopic)
            as String;
        s.sGap = WatchUi.loadResource(Rez.Strings.StatusGap) as String;
        s.sLowHr = WatchUi.loadResource(Rez.Strings.StatusLowHr) as String;
        s.sFlat = WatchUi.loadResource(Rez.Strings.StatusFlat) as String;
        s.sBleErr = WatchUi.loadResource(Rez.Strings.StatusBleErr) as String;
        s.sBlePair = WatchUi.loadResource(Rez.Strings.StatusBlePair) as String;
        s.sBleConnect = WatchUi.loadResource(Rez.Strings.StatusBleConnect)
            as String;
        s.sBleService = WatchUi.loadResource(Rez.Strings.StatusBleService)
            as String;
        s.sBleDrop = WatchUi.loadResource(Rez.Strings.StatusBleDrop) as String;
        s.sBleFilter = WatchUi.loadResource(Rez.Strings.StatusBleFilter)
            as String;
        s.sUnitBpm = WatchUi.loadResource(Rez.Strings.UnitBpm) as String;
        s.sUnitPaceKm = WatchUi.loadResource(Rez.Strings.UnitPaceKm) as String;
        s.sUnitPaceMi = WatchUi.loadResource(Rez.Strings.UnitPaceMi) as String;
        s.sUnitKmh = WatchUi.loadResource(Rez.Strings.UnitKmh) as String;
        s.sUnitMph = WatchUi.loadResource(Rez.Strings.UnitMph) as String;
        s.sWatt = WatchUi.loadResource(Rez.Strings.UnitWatt) as String;
        s.sAlphaShort = WatchUi.loadResource(Rez.Strings.LabelAlpha1Short)
            as String;
        s.sLabelHr = WatchUi.loadResource(Rez.Strings.LabelHr) as String;
        s.sUnitPct = WatchUi.loadResource(Rez.Strings.UnitPct) as String;
        s.sLabelCadence = WatchUi.loadResource(Rez.Strings.LabelCadence)
            as String;
        s.sLabelReadiness = WatchUi.loadResource(Rez.Strings.LabelReadiness)
            as String;
        s.sRdyCal = WatchUi.loadResource(Rez.Strings.StatusRdyCal) as String;
        s.sRdyTitle = WatchUi.loadResource(Rez.Strings.AlertRdyTitle) as String;
        s.sRdyPrime = WatchUi.loadResource(Rez.Strings.AlertRdyPrime) as String;
        s.sRdyReady = WatchUi.loadResource(Rez.Strings.AlertRdyReady) as String;
        s.sRdyCaution = WatchUi.loadResource(Rez.Strings.AlertRdyCaution)
            as String;
        s.sRdyRecover = WatchUi.loadResource(Rez.Strings.AlertRdyRecover)
            as String;
        s.sRdyCalDesc = WatchUi.loadResource(Rez.Strings.AlertRdyCalDesc)
            as String;
        s.statusText = s.sSearching;
        s.hrBpmText = s.hrText + " " + s.sUnitBpm;
    }

    private function applyConfig() as Void {
        _st.vt1 = _cfg.vt1;
        _st.vt2 = _cfg.vt2;
        _st.updateThresholds();
        _st.updateZoneLabels();
        _st.bike = resolveBike();
        _isStatutePace =
            (System.getDeviceSettings().paceUnits == System.UNIT_STATUTE);
        rebuildBikeLabels();
        _readiness.configure(_cfg);
        _engine.setArtMaxPct(_cfg.artMaxPct.toFloat());
    }

    private function rebuildBikeLabels() as Void {
        var st = _st;
        _lblPower = (_cfg.powerAvgS > 1)
            ? st.sWatt + " " + _cfg.powerAvgS + "s" : st.sWatt;
        _lblLapWatt = st.sLap + " " + st.sWatt;
        _lblSpeedUnit = _isStatutePace ? st.sUnitMph : st.sUnitKmh;
        _lblLapSpeed = st.sLap + " " + _lblSpeedUnit;
        _lblLapAlpha = st.sLap + " " + st.sAlphaShort;
        _lblAlphaAvg = st.sAlphaShort + " " + _cfg.alphaAvgMin + "m";
        _lblArtPct = st.sArtifacts + " " + st.sUnitPct;
        _lblBatPct = st.sBattery + " " + st.sUnitPct;
    }

    private function refreshAlphaAvg() as Void {
        var avg = _bike.alphaAvg(_seconds, _cfg.alphaAvgMin * 60);
        if (avg != _st.alphaAvg) {
            _st.alphaAvg = avg;
            _cAlphaAvgVal = alphaOrDash(avg);
        }
    }

    // Whether the bike set (power, lap power, lap alpha1, alpha1 of the last
    // N minutes) replaces pace. Auto follows the activity profile, so it is on
    // for every Edge activity on a cycling profile and for a watch on a bike
    // profile; before the profile is known it stays off.
    private function resolveBike() as Boolean {
        if (_cfg.metricsMode == MetricsMode.BIKE) {
            return true;
        }
        if (_cfg.metricsMode == MetricsMode.RUN) {
            return false;
        }
        try {
            if (Activity has :getProfileInfo) {
                var pi = Activity.getProfileInfo();
                if (pi != null) {
                    var sp = pi.sport;
                    return sp == Activity.SPORT_CYCLING
                        || sp == Activity.SPORT_E_BIKING;
                }
            }
        } catch (ex) {
        }
        return false;
    }

    private function startSensors() as Void {
        if (replayActive()) {
            _sensors.startWithoutRadios();
        } else {
            _sensors.start(_cfg);
        }
    }

    public function compute(info as Activity.Info) as Void {
        var t0 = System.getTimer();
        try {
            _seconds += 1;
            if (!_started) {
                _started = true;
                if (info.timerTime != null && (info.timerTime as Number) > 2000) {
                    _feed.markBreak();
                }
                startSensors();
            }
            _sensors.tick();
            if (_seconds % PROFILE_EVERY_S == 1) {
                _st.bike = resolveBike();
            }
            var mile = (System.getDeviceSettings().paceUnits
                        == System.UNIT_STATUTE);
            if (mile != _isStatutePace) {
                _isStatutePace = mile;
                rebuildBikeLabels();
            }
            _bike.pushPower(powerOf(info));
            replayStep();
            drainBeats();
            checkStale();
            engineTick();
            var ed = info.elapsedDistance;
            if (ed != null) {
                _lastElapsedDist = ed.toFloat();
            }
            var tt = info.timerTime;
            if (tt != null) {
                _lastTimerMs = tt;
            }
            onEvaluationUpdate(info);
            refresh(info);
            writeFit(info);
        } catch (ex) {
            _errors += 1;
        }
        debugLog(t0);
    }

    public function onLayout(dc as Graphics.Dc) as Void {
        try {
            var obs = getObscurityFlags();
            if (_layoutCache == null) {
                _layoutCache = new Layouts.LayoutCache(dc, obs);
            } else {
                (_layoutCache as Layouts.LayoutCache).update(dc, obs);
            }
        } catch (ex) {
        }
    }

    public function onUpdate(dc as Graphics.Dc) as Void {
        var t0 = drawStart();
        try {
            var obs = getObscurityFlags();
            if (_layoutCache == null) {
                _layoutCache = new Layouts.LayoutCache(dc, obs);
            }
            Layouts.drawWithCache(dc, _st, getBackgroundColor(), obs,
                                  _layoutCache as Layouts.LayoutCache);
        } catch (ex) {
        }
        drawEnd(t0);
    }

    // Moves at most RR_SLOTS queued beats into the engine; the rest waits for
    // the next second.
    private function drainBeats() as Void {
        var had = _beats.haveBeat();
        _beats.drain(Limits.RR_SLOTS);
        if (!had && _beats.haveBeat()) {
            _firstBeatSec = _seconds;
        }
    }

    // The raw beats whose verdict became final (and the gap markers) go to
    // this second's FIT arrays, as many as fit; the rest wait in the engine.
    // The firmware writes no RECORD while the activity timer is not running:
    // then they are discarded instead, and the next recorded second starts
    // with a GAP marker (VerdictFeed).
    private function stageVerdicts(timerOn as Boolean) as Void {
        _feed.feed(timerOn, _engine, _fit);
    }

    private function isTimerOn(info as Activity.Info) as Boolean {
        var ts = info.timerState;
        return ts != null && ts == Activity.TIMER_STATE_ON;
    }

    // A strap that stays connected but stops delivering beats must not leave
    // a stale alpha1 on the screen: after GAP_MS the value is hidden (the
    // engine is not touched: the beat may come back within G_SOFT_MS and the
    // window is kept), after G_SOFT_MS the window starts again.
    private function checkStale() as Void {
        var ms = _sensors.msSinceLastBeat();
        _stale = ms > Limits.GAP_MS;
        _beats.onSilence(ms);
    }

    private function pushTrend(a as Float) as Void {
        if (_trendCount < Limits.TREND_N) {
            _trendBuf[(_trendHead + _trendCount) % Limits.TREND_N] = a;
            _trendCount += 1;
        } else {
            _trendBuf[_trendHead] = a;
            _trendHead = (_trendHead + 1) % Limits.TREND_N;
        }
        if (_trendCount >= 3) {
            var oldest = _trendBuf[_trendHead];
            var newest = _trendBuf[(_trendHead + _trendCount - 1) % Limits.TREND_N];
            var diff = newest - oldest;
            _st.trend = (diff >= 0.04f) ? 1 : ((diff <= -0.04f) ? -1 : 0);
        } else {
            _st.trend = -2;
        }
    }

    private function pushLapEnd(a as Float) as Void {
        if (_lapEndCount < Limits.LAP_END_N) {
            _lapEndBuf[(_lapEndHead + _lapEndCount) % Limits.LAP_END_N] = a;
            _lapEndCount += 1;
        } else {
            _lapEndBuf[_lapEndHead] = a;
            _lapEndHead = (_lapEndHead + 1) % Limits.LAP_END_N;
        }
    }

    private function meanLapEnd() as Float {
        if (_lapEndCount < Limits.LAP_END_MIN) {
            return Limits.FIT_NONE;
        }
        var sum = 0.0f;
        for (var i = 0; i < _lapEndCount; i += 1) {
            sum += _lapEndBuf[(_lapEndHead + i) % Limits.LAP_END_N];
        }
        return sum / _lapEndCount.toFloat();
    }

    private function triggerAlert(isVt2 as Boolean) as Void {
        if (Attention has :vibrate) {
            try {
                if (isVt2) {
                    Attention.vibrate([new Attention.VibeProfile(75, 250),
                                       new Attention.VibeProfile(0, 120),
                                       new Attention.VibeProfile(100, 350)]);
                } else {
                    Attention.vibrate([new Attention.VibeProfile(60, 300)]);
                }
            } catch (ex) {
            }
        } else if (Attention has :playTone) {
            try {
                Attention.playTone(
                    isVt2 ? Attention.TONE_ALERT_HI : Attention.TONE_ALERT_LO);
            } catch (ex) {
            }
        }
    }

    // Distinct informational cue when Warm-up Readiness locks (two light taps
    // / TONE_SUCCESS), separate from VT1/VT2 threshold-breach alerts and active
    // even when zone alerts are turned off.
    private function triggerReadinessCue() as Void {
        if (Attention has :vibrate) {
            try {
                Attention.vibrate([new Attention.VibeProfile(40, 100),
                                   new Attention.VibeProfile(0, 80),
                                   new Attention.VibeProfile(40, 100)]);
            } catch (ex) {
            }
        } else if (Attention has :playTone) {
            try {
                Attention.playTone(Attention.TONE_SUCCESS);
            } catch (ex) {
            }
        }
    }

    private function checkAlerts(a as Float, trans as Boolean) as Void {
        if (_cfg.alertMode == AlertMode.OFF) {
            return;
        }
        if (trans) {
            _vt1BelowRun = 0;
            _vt2BelowRun = 0;
            return;
        }
        if (a >= _st.vt1 + 0.03f) {
            _vt1Armed = true;
        }
        if (a >= _st.vt2 + 0.03f) {
            _vt2Armed = true;
        }
        _vt1BelowRun = (a < _st.vt1) ? (_vt1BelowRun + 1) : 0;
        _vt2BelowRun = (a < _st.vt2) ? (_vt2BelowRun + 1) : 0;

        if (_seconds - _lastAlertSec < Limits.ALERT_COOLDOWN_S) {
            return;
        }
        if (_cfg.alertMode == AlertMode.VT1_VT2 && _vt2Armed
                && _vt2BelowRun >= Limits.ALERT_CONSEC) {
            triggerAlert(true);
            _vt2Armed = false;
            _vt1Armed = false;
            _lastAlertSec = _seconds;
        } else if (_vt1Armed && _vt1BelowRun >= Limits.ALERT_CONSEC) {
            triggerAlert(false);
            _vt1Armed = false;
            _lastAlertSec = _seconds;
        }
    }

    private function onEvaluationUpdate(info as Activity.Info) as Void {
        var ec = _engine.getEvalCount();
        if (ec == _lastEvalCount) {
            return;
        }
        _lastEvalCount = ec;
        var valid = _engine.isValid() && !_stale;
        if (!valid) {
            _vt1BelowRun = 0;
            _vt2BelowRun = 0;
            if (_engine.isAfterGap() || _engine.getWindowBeats() == 0) {
                _trendHead = 0;
                _trendCount = 0;
                _st.trend = -2;
            }
            return;
        }
        var a = _engine.getAlpha1();
        pushTrend(a);
        if (!_engine.isTransitional()) {
            _bike.pushAlpha(_seconds, a);
        }
        if (isTimerOn(info)) {
            if (_lapSec >= Limits.LAP_SETTLE_S) {
                _lapSum += a;
                _lapCount += 1;
                var trans = _engine.isTransitional();
                if (!trans) {
                    pushLapEnd(a);
                }
                _fit.writeLap(_lapSum / _lapCount.toFloat(), meanLapEnd());
            }
            checkAlerts(a, _engine.isTransitional());
            var hrNow = _cfg.hrFromWatch ? 0 : _sensors.getHr();
            if (hrNow <= 0) {
                var wHr = info.currentHeartRate;
                hrNow = (wHr != null) ? wHr : 0;
            }
            var altNow = (info.altitude != null)
                ? (info.altitude as Float) : null;
            var distNow = (info.elapsedDistance != null)
                ? (info.elapsedDistance as Float) : -1.0f;
            var skipGrade = _st.bike && _bike.everHadPower();
            _readiness.setBikeProfile(_st.bike);
            var lockedNow = _readiness.onEvalWithTerrain(
                _timerSec, _seconds, a, _engine.getArtifactPct(),
                _engine.isTransitional(), hrNow, altNow, distNow, skipGrade);
            if (lockedNow) {
                showReadinessAlert();
                triggerReadinessCue();
            }
        }
    }

    private function refresh(info as Activity.Info) as Void {
        var st = _st;
        var valid = _engine.isValid() && !_stale;
        st.valid = valid;
        st.alpha1 = _engine.getAlpha1();
        st.transitional = valid && _engine.isTransitional();
        if (valid != _cAlphaValid || (valid && st.alpha1 != _cAlphaVal)) {
            _cAlphaValid = valid;
            _cAlphaVal = st.alpha1;
            st.alphaText = valid ? st.alpha1.format("%.2f") : "--";
        }
        st.artifactPct = _engine.getArtifactPct();
        var artShow = (_engine.getWindowBeats() >= Limits.ART_DISPLAY_MIN);
        if (artShow != _cArtShow || (artShow && st.artifactPct != _cArtPct)) {
            _cArtShow = artShow;
            _cArtPct = st.artifactPct;
            if (artShow) {
                var pctStr = st.artifactPct.format("%.0f");
                st.artifactText = st.sArtifacts + " " + pctStr + "%";
                _cArtBikeVal = pctStr;
            } else {
                st.artifactText = "";
                _cArtBikeVal = "--";
            }
        }
        st.statusText = statusText();
        st.updateZoneLabels();

        var hr = _cfg.hrFromWatch ? 0 : _sensors.getHr();
        if (hr <= 0) {
            var watchHr = info.currentHeartRate;
            hr = (watchHr != null) ? watchHr : 0;
        }
        if (hr > 0) {
            st.hrText = hr.toString();
            st.hrNumeric = true;
        } else {
            st.hrText = "--";
            st.hrNumeric = false;
        }
        st.hrBpmText = st.hrText + " " + st.sUnitBpm;

        if (!st.bike) {
            refreshPace(info);
        }

        var bat = _sensors.getBattery();
        if (bat != _cBat) {
            _cBat = bat;
            if (bat >= 0) {
                _cBatBikeVal = bat.toString();
                st.batteryText = st.sBattery + " " + _cBatBikeVal + "%";
            } else {
                _cBatBikeVal = "--";
                st.batteryText = "";
            }
        }
        if (_lapCount != _cLapCount) {
            _cLapCount = _lapCount;
            if (_lapCount > 0) {
                st.lapAlpha1 = _lapSum / _lapCount.toFloat();
                _cLapAlphaVal = st.lapAlpha1.format("%.2f");
                st.lapText = st.sLap + " " + _cLapAlphaVal;
            } else {
                st.lapAlpha1 = -1.0f;
                _cLapAlphaVal = "--";
                st.lapText = "";
            }
        }
        var showBat = bat >= 0
            && (bat <= 20
                || (_firstBeatSec >= 0 && (_seconds - _firstBeatSec) <= 30));
        if (showBat && bat <= 20) {
            st.row2RightText = st.batteryText;
            st.row2RightColor = 5;
        } else if (_readiness.shouldShow(_seconds)) {
            st.row2RightText = _readiness.formatBadge(
                st.sLabelReadiness, st.sRdyCal);
            st.row2RightColor = _readiness.colorCode();
        } else if (showBat) {
            st.row2RightText = st.batteryText;
            st.row2RightColor = 0;
        } else {
            st.row2RightText = (st.lapText.length() > 0)
                ? st.lapText : st.batteryText;
            st.row2RightColor = 0;
        }

        if (st.bike) {
            refreshBike(info);
        }

        if (_seconds % SPARK_EVERY_S == 0) {
            st.pushSpark(valid ? st.alpha1 : Limits.SPARK_NONE);
        }
    }

    private function wattsText(p as Float) as String {
        return (p >= 0.0f) ? (p + 0.5f).toNumber().toString() : "--";
    }

    private function alphaOrDash(a as Float) as String {
        return (a >= 0.0f) ? a.format("%.2f") : "--";
    }

    private function lapSpeed() as Float? {
        var dt = _lastTimerMs - _lapStartMs;
        var dd = _lastElapsedDist - _lapStartDist;
        return (dt >= 3000 && dd >= 0.0f)
            ? dd / (dt.toFloat() / 1000.0f) : null;
    }

    // The bike set, as the texts the layouts draw (bikeCard*[0..6]): slots
    // 1..7 of the 4x2 cockpit grid after live alpha1 (power/HR, HR/speed,
    // lap power/lap speed, lap alpha1, rolling alpha1, artifact %,
    // cadence/battery).
    private function refreshBike(info as Activity.Info) as Void {
        var st = _st;
        st.hasPower = _bike.everHadPower();
        refreshAlphaAvg();

        var lapA1Val = _cLapAlphaVal;
        var lapA1Color = 3;
        if (st.lapAlpha1 >= 0.0f) {
            lapA1Color = 1;
        } else if (isTimerOn(info) && _lapSec > 0
                && _lapSec < Limits.LAP_SETTLE_S) {
            lapA1Val = (Limits.LAP_SETTLE_S - _lapSec) + "s";
            lapA1Color = 3;
        }

        var cad = cadenceOf(info);
        if (cad != null && cad > 0) {
            _everCadence = true;
        }

        if (st.hasPower) {
            st.wText = wattsText(_bike.power(_cfg.powerAvgS));
            st.wNumeric = !st.wText.equals("--");
            st.wCaption = _lblPower;
            st.bikeCardLabels[0] = _lblPower;
            st.bikeCardVals[0] = st.wText;
            st.bikeCardColors[0] = st.wNumeric ? 0 : 3;
            st.bikeCardNumeric[0] = st.wNumeric;

            st.bikeCardLabels[1] = st.sLabelHr;
            st.bikeCardVals[1] = st.hrText;
            st.bikeCardColors[1] = st.hrNumeric ? 0 : 3;
            st.bikeCardNumeric[1] = st.hrNumeric;

            var lapWVal = wattsText(_bike.lapPower());
            var lapWNum = !lapWVal.equals("--");
            st.bikeCardLabels[2] = _lblLapWatt;
            st.bikeCardVals[2] = lapWVal;
            st.bikeCardColors[2] = lapWNum ? 0 : 3;
            st.bikeCardNumeric[2] = lapWNum;
        } else {
            st.wText = st.hrText;
            st.wNumeric = st.hrNumeric;
            st.wCaption = st.sUnitBpm;
            st.bikeCardLabels[0] = st.sLabelHr;
            st.bikeCardVals[0] = st.hrText;
            st.bikeCardColors[0] = st.hrNumeric ? 0 : 3;
            st.bikeCardNumeric[0] = st.hrNumeric;

            var spd = speedOf(info);
            var factor = _isStatutePace ? 2.236936f : 3.6f;
            var spdVal = (spd != null) ? (spd * factor).format("%.1f") : "--";
            st.bikeCardLabels[1] = _lblSpeedUnit;
            st.bikeCardVals[1] = spdVal;
            st.bikeCardColors[1] = spdVal.equals("--") ? 3 : 0;
            st.bikeCardNumeric[1] = (spd != null && spd >= 0.0f);

            var ls = lapSpeed();
            var lapSpdVal = (ls != null) ? (ls * factor).format("%.1f") : "--";
            st.bikeCardLabels[2] = _lblLapSpeed;
            st.bikeCardVals[2] = lapSpdVal;
            st.bikeCardColors[2] = lapSpdVal.equals("--") ? 3 : 0;
            st.bikeCardNumeric[2] = (ls != null);
        }

        st.bikeCardLabels[3] = _lblLapAlpha;
        st.bikeCardVals[3] = lapA1Val;
        st.bikeCardColors[3] = lapA1Color;
        st.bikeCardNumeric[3] = (st.lapAlpha1 >= 0.0f);

        st.bikeCardLabels[4] = _lblAlphaAvg;
        st.bikeCardVals[4] = _cAlphaAvgVal;
        st.bikeCardColors[4] = (st.alphaAvg >= 0.0f) ? 2 : 3;
        st.bikeCardNumeric[4] = (st.alphaAvg >= 0.0f);

        st.bikeCardLabels[5] = _lblArtPct;
        st.bikeCardVals[5] = _cArtBikeVal;
        st.bikeCardColors[5] = _cArtShow ? 4 : 3;
        st.bikeCardNumeric[5] = _cArtShow;

        var bat = _sensors.getBattery();
        var batLow = (bat >= 0 && bat <= 20);
        var showBat = batLow
            || (bat >= 0 && _firstBeatSec >= 0
                && (_seconds - _firstBeatSec) <= 30);
        if (batLow) {
            st.bikeCardLabels[6] = _lblBatPct;
            st.bikeCardVals[6] = _cBatBikeVal;
            st.bikeCardColors[6] = 5;
            st.bikeCardNumeric[6] = true;
        } else if (_readiness.shouldShow(_seconds)) {
            var rdyCal = _readiness.isCalibrating();
            st.bikeCardLabels[6] = st.sLabelReadiness;
            st.bikeCardVals[6] = rdyCal
                ? (st.sRdyCal + " " + _readiness.calProgressText())
                : (_readiness.getScore() + 0.5f).toNumber().toString();
            st.bikeCardColors[6] = _readiness.colorCode();
            st.bikeCardNumeric[6] = !rdyCal;
        } else if (showBat) {
            st.bikeCardLabels[6] = _lblBatPct;
            st.bikeCardVals[6] = _cBatBikeVal;
            st.bikeCardColors[6] = 0;
            st.bikeCardNumeric[6] = true;
        } else if (cad != null && (cad > 0 || _everCadence)) {
            st.bikeCardLabels[6] = st.sLabelCadence;
            st.bikeCardVals[6] = cad.toString();
            st.bikeCardColors[6] = 0;
            st.bikeCardNumeric[6] = (cad >= 0);
        } else if (bat >= 0) {
            st.bikeCardLabels[6] = _lblBatPct;
            st.bikeCardVals[6] = _cBatBikeVal;
            st.bikeCardColors[6] = 0;
            st.bikeCardNumeric[6] = true;
        } else {
            st.bikeCardLabels[6] = st.sLabelCadence;
            st.bikeCardVals[6] = "--";
            st.bikeCardColors[6] = 3;
            st.bikeCardNumeric[6] = false;
        }
    }

    // Maps BLE failure codes to plain-language cues, or null when none.
    private function bleErrorText(err as Number) as String? {
        var st = _st;
        if (err == BLE_E_PROFILE || err == BLE_E_SCAN) {
            return st.sBleErr;
        }
        if (err == BLE_E_PAIR) {
            return st.sBlePair;
        }
        if (err == BLE_E_CONNECT) {
            return st.sBleConnect;
        }
        if (err == BLE_E_SERVICE || err == BLE_E_WRITE) {
            return st.sBleService;
        }
        if (err == BLE_E_DROP) {
            return st.sBleDrop;
        }
        return null;
    }

    // The reason shown instead of the value (alpha1 is "--" then).
    private function statusText() as String {
        var st = _st;
        if (_engine.getTotalBeats() == 0) {
            if (_sensors.getStatus() == StrapStatus.NO_RR) {
                return st.sNoRr;
            }
            var bleText = bleErrorText(_sensors.getBleError());
            if (bleText != null) {
                return bleText;
            }
            if (_sensors.isBleFilterWaiting()) {
                return st.sBleFilter;
            }
            return st.sSearching;
        }
        if (_stale) {
            if (_sensors.getStatus() == StrapStatus.NO_RR) {
                return st.sNoRr;
            }
            if (_sensors.getBleError() == BLE_E_DROP) {
                return st.sBleDrop;
            }
            return st.sSignal;
        }
        var reason = _engine.getReason();
        if (reason == Alpha1Reason.FEW_BEATS) {
            return st.sLowHr;
        }
        if (reason == Alpha1Reason.ARTIFACTS) {
            return _engine.isEctopicGated() ? st.sEctopic : st.sArtifactsHigh;
        }
        if (reason == Alpha1Reason.BURST) {
            return st.sArtifactsHigh;
        }
        if (reason == Alpha1Reason.GAPS) {
            return st.sGap;
        }
        if (reason == Alpha1Reason.DEGENERATE) {
            return st.sFlat;
        }
        var rem = _engine.getWarmupRemainingSec();
        var base = _engine.isAfterGap() ? st.sGap : st.sWarmup;
        return (rem > 0) ? (base + " " + rem + "s") : base;
    }

    // Pace (or speed, or lap average pace) in the watch's pace units.
    private function refreshPace(info as Activity.Info) as Void {
        var st = _st;
        var speed = speedOf(info);
        if (_cfg.paceMode == PaceMode.LAP_PACE) {
            var ls = lapSpeed();
            if (ls != null) {
                speed = ls;
            }
        }
        var mile = _isStatutePace;
        if (_cfg.paceMode == PaceMode.SPEED) {
            st.paceUnit = mile ? st.sUnitMph : st.sUnitKmh;
            st.paceText = (speed != null)
                ? (speed * (mile ? 2.236936f : 3.6f)).format("%.1f") : "--";
            st.paceNumeric = (speed != null && speed >= 0.0f);
        } else {
            st.paceUnit = mile ? st.sUnitPaceMi : st.sUnitPaceKm;
            if (speed != null && speed >= 0.3f) {
                var sec = ((mile ? 1609.344f : 1000.0f) / speed).toNumber();
                st.paceText = (sec / 60) + ":" + (sec % 60).format("%02d");
            } else {
                st.paceText = "--:--";
            }
            st.paceNumeric = false;
        }
        st.paceFullText = st.paceText + " " + st.paceUnit;
    }

    private function flushSession() as Void {
        if (_timerSec > 0) {
            _fit.writeSession(
                (_validSec > 0) ? _alphaSum / _validSec : 0.0f,
                _belowVt1Sec, _belowVt2Sec, 100.0f * _validSec / _timerSec,
                _readiness.getWarmupA1(), _readiness.getScore());
        }
    }

    private function writeFit(info as Activity.Info) as Void {
        var st = _st;
        var timerOn = isTimerOn(info);
        stageVerdicts(timerOn);
        _fit.writeRecord(st.valid ? st.alpha1 : Limits.FIT_NONE,
                         (_engine.getWindowBeats() > 0)
                             ? st.artifactPct : Limits.FIT_NONE,
                         st.transitional ? 1 : 0);

        if (timerOn) {
            _timerSec += 1;
            _lapSec += 1;
            _bike.lapAddPower(powerOf(info));
            if (st.valid) {
                _validSec += 1;
                _alphaSum += st.alpha1;
                if (st.alpha1 < st.vt1) {
                    _belowVt1Sec += 1;
                }
                if (st.alpha1 < st.vt2) {
                    _belowVt2Sec += 1;
                }
            }
        }
        if (_seconds % SESSION_EVERY_S == 0) {
            flushSession();
        }
    }

    // --- Debug builds only: synthetic RR replay and memory/time log. ---

    (:debug) private var _replay as ReplaySource? = null;
    (:debug) private var _minFree as Number = 0x7FFFFFFF;
    (:debug) private var _maxMs as Number = 0;
    (:debug) private var _drawCount as Number = 0;
    (:debug) private var _drawSumMs as Number = 0;
    (:debug) private var _drawMaxMs as Number = 0;
    // Slowest engine.tick() per phase P0..P9, in ms.
    (:debug) private var _phaseMax as Array<Number> =
        new [Limits.ENGINE_PERIOD] as Array<Number>;

    (:debug)
    private function initDebug() as Void {
        for (var i = 0; i < Limits.ENGINE_PERIOD; i += 1) {
            _phaseMax[i] = 0;
        }
        if (Settings.flag("debugReplay", false)) {
            _replay = new ReplaySource(_sensors, _engine);
        }
    }

    (:release)
    private function initDebug() as Void {
    }

    (:debug)
    private function replayActive() as Boolean {
        return _replay != null;
    }

    (:release)
    private function replayActive() as Boolean {
        return false;
    }

    (:debug)
    private function speedOf(info as Activity.Info) as Float? {
        var r = _replay;
        return (r != null) ? r.speed() : info.currentSpeed;
    }

    (:release)
    private function speedOf(info as Activity.Info) as Float? {
        return info.currentSpeed;
    }

    (:debug)
    private function powerOf(info as Activity.Info) as Number? {
        var r = _replay;
        return (r != null) ? r.power() : info.currentPower;
    }

    (:release)
    private function powerOf(info as Activity.Info) as Number? {
        return info.currentPower;
    }

    (:debug)
    private function cadenceOf(info as Activity.Info) as Number? {
        var r = _replay;
        return (r != null) ? r.cadence() : info.currentCadence;
    }

    (:release)
    private function cadenceOf(info as Activity.Info) as Number? {
        return info.currentCadence;
    }

    // Native Garmin DataFieldAlert banner (Performance Condition style),
    // shown once when warm-up readiness locks, even on other data screens.
    private function showReadinessAlert() as Void {
        if (!(self has :showAlert)) {
            return;
        }
        try {
            var st = _st;
            var tier = _readiness.tierCode();
            var valText = "";
            var tierText = "";
            if (tier == 0) {
                valText = _readiness.calProgressText();
                tierText = st.sRdyCalDesc;
            } else {
                valText = (_readiness.getScore() + 0.5f).toNumber().toString();
                if (tier == 1) {
                    tierText = st.sRdyPrime;
                } else if (tier == 2) {
                    tierText = st.sRdyReady;
                } else if (tier == 3) {
                    tierText = st.sRdyCaution;
                } else {
                    tierText = st.sRdyRecover;
                }
            }
            var detail = st.sAlphaShort + " "
                + _readiness.getWarmupA1().format("%.2f") + " | "
                + (_readiness.getWarmupHr() + 0.5f).toNumber() + " "
                + st.sUnitBpm;
            if (_readiness.isHypoxic() && _readiness.getWarmupAlt() > -500.0f) {
                detail += " | "
                    + (_readiness.getWarmupAlt() + 0.5f).toNumber() + "m";
            }
            showAlert(new ReadinessAlert(
                st.sRdyTitle, valText, tierText, detail,
                _readiness.accentColor()));
        } catch (ex) {
        }
    }

    (:debug)
    private function replayStep() as Void {
        var r = _replay;
        if (r != null) {
            r.advance(System.getTimer());
        }
    }

    (:release)
    private function replayStep() as Void {
    }

    (:debug)
    private function engineTick() as Void {
        var ph = _engine.getTickPhase();
        var t = System.getTimer();
        _engine.tick();
        var ms = System.getTimer() - t;
        if (ms > _phaseMax[ph]) {
            _phaseMax[ph] = ms;
        }
    }

    (:release)
    private function engineTick() as Void {
        _engine.tick();
    }

    (:debug)
    private function phaseTimes() as String {
        var s = "" + _phaseMax[0];
        for (var i = 1; i < Limits.ENGINE_PERIOD; i += 1) {
            s += "/" + _phaseMax[i];
        }
        return s;
    }

    (:debug)
    private function drawStart() as Number {
        return System.getTimer();
    }

    (:release)
    private function drawStart() as Number {
        return 0;
    }

    (:debug)
    private function drawEnd(t0 as Number) as Void {
        var ms = System.getTimer() - t0;
        _drawCount += 1;
        _drawSumMs += ms;
        if (ms > _drawMaxMs) {
            _drawMaxMs = ms;
        }
    }

    (:release)
    private function drawEnd(t0 as Number) as Void {
    }

    // One line every 10 s: free heap, its minimum so far, slowest compute()
    // and onUpdate() timing statistics.
    (:debug)
    private function debugLog(t0 as Number) as Void {
        var stats = System.getSystemStats();
        var ms = System.getTimer() - t0;
        if (stats.freeMemory < _minFree) {
            _minFree = stats.freeMemory;
        }
        if (ms > _maxMs) {
            _maxMs = ms;
        }
        if (_seconds % 10 == 0) {
            var drawAvg = (_drawCount > 0)
                ? (_drawSumMs.toFloat() / _drawCount.toFloat()).format("%.1f")
                : "0.0";
            System.println("A1DBG s=" + _seconds + " free=" + stats.freeMemory
                + " minfree=" + _minFree + " used=" + stats.usedMemory
                + " total=" + stats.totalMemory + " maxms=" + _maxMs
                + " drawavg=" + drawAvg + " drawmax=" + _drawMaxMs
                + " draws=" + _drawCount
                + " alpha=" + _st.alphaText + (_st.transitional ? "~" : "")
                + " art=" + _st.artifactText + " win=" + _engine.getWindowBeats()
                + " evals=" + _engine.getEvalCount() + " phms=" + phaseTimes()
                + " hr=" + _st.hrText + " q=" + _queue.size()
                + " errors=" + _errors + " fit=" + _fit.summary()
                + " status=" + _st.statusText);
        }
    }

    (:release)
    private function debugLog(t0 as Number) as Void {
    }
}
