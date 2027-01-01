import assert from "node:assert/strict";
import test from "node:test";
import { RunningDetector, detectorMath } from "../public/run-detector.js";

const SAMPLE_STEP_MS = 1000 / 60;

test("灵敏度可识别轻摆，校准不会重置调节值", () => {
  const light = t => {
    const phase = detectorMath.TAU * 0.86 * t;
    return {
      accelerationIncludingGravity: { x: 1.42 * Math.sin(phase), y: 0, z: 9.81 },
      rotationRate: { alpha: 0, beta: 21 * Math.sin(phase), gamma: 0 },
    };
  };
  const detect = (gain, sample = light) => {
    const detector = new RunningDetector();
    detector.setSensitivity(gain);
    detector.beginCalibration(0);
    feed(detector, 0, 1300, false);
    const result = feedCustom(detector, 1300, 6300, sample);
    assert.equal(detector.gain, gain);
    const idle = feedCustom(detector, 6300, 10200, noisyStillEvent);
    assert.equal(idle.running, false);
    return result.running;
  };
  assert.equal(detect(0.6), false);
  assert.equal(detect(1.8), true);
  assert.equal(detect(1.8, t => ({ ...light(t), rotationRate: null })), true);
});

function syntheticMotion(timeSeconds, running) {
  const swingFrequency = 0.86;
  const phase = detectorMath.TAU * swingFrequency * timeSeconds;
  const swing = running ? 2.8 * Math.sin(phase) : 0;
  const bounce = running ? 0.35 * Math.sin(phase * 2) : 0;
  const gyro = running ? 52 * Math.sin(phase + 0.35) : 0;
  return {
    accelerationIncludingGravity: {
      x: swing,
      y: 0.18 * Math.sin(phase),
      z: 9.80665 + bounce,
    },
    rotationRate: {
      alpha: 0,
      beta: gyro,
      gamma: gyro * 0.18,
    },
  };
}

function feed(detector, startMs, endMs, running, callback) {
  let snapshot = detector.getSnapshot(startMs);
  let lastAnalyzedAt = startMs;
  for (let now = startMs; now <= endMs; now += SAMPLE_STEP_MS) {
    detector.addMotion(syntheticMotion(now / 1000, running), now);
    if (now - lastAnalyzedAt >= detector.analysisIntervalMs) {
      lastAnalyzedAt = now;
      snapshot = detector.analyze(now);
      callback?.(snapshot, now);
    }
  }
  return detector.analyze(endMs);
}

function noisyStillEvent(timeSeconds) {
  return {
    accelerationIncludingGravity: {
      x: 0.28 * Math.sin(detectorMath.TAU * 1.3 * timeSeconds)
        + 0.12 * Math.sin(detectorMath.TAU * 3.1 * timeSeconds),
      y: 0.16 * Math.sin(detectorMath.TAU * 1.1 * timeSeconds),
      z: 9.80665 + 0.22 * Math.sin(detectorMath.TAU * 2.3 * timeSeconds),
    },
    rotationRate: {
      alpha: 3 * Math.sin(detectorMath.TAU * 0.7 * timeSeconds),
      beta: 12 * Math.sin(detectorMath.TAU * 1.8 * timeSeconds),
      gamma: 5 * Math.sin(detectorMath.TAU * 1.1 * timeSeconds),
    },
  };
}

function shakyStopEvent(timeSeconds) {
  return {
    accelerationIncludingGravity: {
      x: 0.55 * Math.sin(detectorMath.TAU * 1.2 * timeSeconds)
        + 0.25 * Math.sin(detectorMath.TAU * 2.6 * timeSeconds),
      y: 0.3 * Math.sin(detectorMath.TAU * 1.5 * timeSeconds),
      z: 9.80665 + 0.38 * Math.sin(detectorMath.TAU * 2.0 * timeSeconds),
    },
    rotationRate: {
      alpha: 15 * Math.sin(detectorMath.TAU * 1.1 * timeSeconds),
      beta: 48 * Math.sin(detectorMath.TAU * 1.6 * timeSeconds),
      gamma: 24 * Math.sin(detectorMath.TAU * 1.0 * timeSeconds),
    },
  };
}

function feedCustom(detector, startMs, endMs, eventFactory, callback) {
  let lastAnalyzedAt = startMs;
  let snapshot = detector.getSnapshot(startMs);
  for (let now = startMs; now <= endMs; now += SAMPLE_STEP_MS) {
    detector.addMotion(eventFactory(now / 1000), now);
    if (now - lastAnalyzedAt >= detector.analysisIntervalMs) {
      lastAnalyzedAt = now;
      snapshot = detector.analyze(now);
      callback?.(snapshot, now);
    }
  }
  return snapshot;
}

test("校准后能识别持续摆臂，并在停止摆臂后切换为已停止", () => {
  const detector = new RunningDetector();
  detector.beginCalibration(0);
  let snapshot = feed(detector, 0, 1300, false);
  assert.equal(snapshot.state, "ready");

  let runningSeen = false;
  let detectedCadence = 0;
  snapshot = feed(detector, 1300, 6300, true, (current) => {
    if (current.running) {
      runningSeen = true;
      detectedCadence = current.cadenceHz;
    }
  });
  assert.equal(runningSeen, true, `未识别跑步状态：${JSON.stringify(snapshot)}`);
  assert.ok(
    Math.abs(detectedCadence - 1.72) <= 0.05,
    `摆臂频率异常：${detectedCadence}`,
  );
  assert.equal(snapshot.running, true);

  let stoppedSeen = false;
  let stoppedAt = null;
  snapshot = feed(detector, 6300, 8500, false, (current, now) => {
    if (!stoppedSeen && current.state === "stopped") {
      stoppedSeen = true;
      stoppedAt = now;
    }
  });
  assert.equal(stoppedSeen, true, `未识别停止状态：${JSON.stringify(snapshot)}`);
  assert.equal(snapshot.running, false);
  assert.ok(stoppedAt !== null);
  assert.ok(
    stoppedAt - 6300 <= 650,
    `停止判定过慢：${Math.round(stoppedAt - 6300)}ms`,
  );
});

test("红灯等外部急停可在同一帧立即结束跑步状态", () => {
  const detector = new RunningDetector();
  detector.beginCalibration(0);
  feed(detector, 0, 1300, false);
  feed(detector, 1300, 6200, true, (snapshot) => {
    if (snapshot.running) {
      const forced = detector.forceStop(6200, "red_light");
      assert.equal(forced.state, "stopped");
      assert.equal(forced.running, false);
      assert.equal(forced.stopReason, "red_light");
    }
  });
});

test("收住摆臂但手部仍轻微抖动时，停止判定仍在 1 秒内生效", () => {
  const detector = new RunningDetector();
  detector.beginCalibration(0);
  feed(detector, 0, 1300, false);
  feed(detector, 1300, 6200, true);

  const stopStartedAt = 6200;
  let stoppedAt = null;
  feedCustom(detector, stopStartedAt, 8200, noisyStillEvent, (snapshot, now) => {
    if (snapshot.state === "stopped" && stoppedAt === null) {
      stoppedAt = now;
    }
  });

  assert.ok(stoppedAt !== null);
  assert.ok(
    stoppedAt - stopStartedAt < 1000,
    `手部轻微抖动时停止过慢：${Math.round(stoppedAt - stopStartedAt)}ms`,
  );
});

test("较明显的手抖仍能通过宽松停止判定结束跑步", () => {
  const detector = new RunningDetector();
  detector.beginCalibration(0);
  feed(detector, 0, 1300, false);
  feed(detector, 1300, 6200, true);

  const stopStartedAt = 6200;
  let stoppedAt = null;
  feedCustom(detector, stopStartedAt, 9000, shakyStopEvent, (snapshot, now) => {
    if (snapshot.state === "stopped" && stoppedAt === null) {
      stoppedAt = now;
    }
  });

  assert.ok(stoppedAt !== null);
  assert.ok(
    stoppedAt - stopStartedAt < 2600,
    `明显手抖时停止过慢：${Math.round(stoppedAt - stopStartedAt)}ms`,
  );
});

test("归一化相关函数能识别合成周期", () => {
  const values = new Float32Array(160);
  for (let index = 0; index < values.length; index += 1) {
    values[index] = Math.sin(index * detectorMath.TAU / 29);
  }
  const result = detectorMath.bestPeriodicity(values, 50, {
    minPeriodSeconds: 0.45,
    maxPeriodSeconds: 1.35,
  });
  assert.ok(result.correlation > 0.9);
  assert.ok(Math.abs(result.period - 29 / 50) < 0.03);
});
