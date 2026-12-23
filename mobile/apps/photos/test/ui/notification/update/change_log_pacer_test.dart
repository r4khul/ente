import "package:flutter_test/flutter_test.dart";
import "package:photos/ui/notification/update/kit/change_log_art.dart";

void main() {
  const quick = 1000.0;
  const fits = quick + ChangeLogPacer.budgetMicros;
  const slow = fits + 1;

  ChangeLogPacer tuned() {
    final pacer = ChangeLogPacer()..canTune = true;
    for (var i = 0; i < 3; i++) {
      pacer.addBaseline(quick);
    }
    return pacer;
  }

  test("draws more per frame while strips fit the budget", () {
    final pacer = tuned();
    while (pacer.wantsTrial) {
      pacer.addTrial(fits);
    }
    expect(pacer.pace, ChangeLogPacer.fullPace);
  });

  test("halves the pace after three slow strips and stays there", () {
    final pacer = tuned()..addTrial(fits);
    final reached = pacer.pace;
    pacer
      ..addTrial(slow)
      ..addTrial(slow);
    expect(pacer.pace, reached);
    pacer.addTrial(slow);
    expect(pacer.pace, reached / 2);
    pacer.addTrial(fits);
    expect(pacer.pace, reached / 2);
    expect(pacer.wantsTrial, isFalse);
  });

  test("never draws less than the slowest pace", () {
    final pacer = tuned();
    for (var i = 0; i < 30 && pacer.wantsTrial; i++) {
      pacer.addTrial(slow);
    }
    expect(pacer.pace, ChangeLogPacer.slowestPace);
    expect(pacer.isStalled, isFalse);
  });

  test("times strips again after a rest", () {
    final pacer = tuned();
    while (pacer.wantsTrial) {
      pacer.addTrial(fits);
    }
    expect(pacer.hasBaseline, isFalse);
    for (var i = 0; i < 64 && !pacer.wantsTrial; i++) {
      pacer.rest();
    }
    expect(pacer.wantsTrial, isTrue);
  });

  test("keeps a pace it had to lower when timing stops", () {
    final pacer = tuned();
    for (var i = 0; i < 3; i++) {
      pacer.addTrial(slow);
    }
    pacer.stopTuning();
    expect(pacer.pace, ChangeLogPacer.slowestPace);
  });

  test("uses a fixed pace when timing is too slow to trust", () {
    final pacer = ChangeLogPacer()..canTune = true;
    for (var i = 0; i < 3; i++) {
      pacer.addBaseline(ChangeLogPacer.steadiestBaselineMicros + 1);
    }
    expect(pacer.wantsTrial, isFalse);
    expect(pacer.pace, ChangeLogPacer.untimedPace);
  });

  test("stops drawing when a timing never returns", () {
    final pacer = tuned()..isTiming = true;
    expect(pacer.holdsFrame(Duration.zero), isTrue);
    expect(pacer.holdsFrame(ChangeLogPacer.patience), isTrue);
    expect(pacer.isStalled, isFalse);
    pacer.holdsFrame(ChangeLogPacer.patience + const Duration(milliseconds: 1));
    expect(pacer.isStalled, isTrue);
  });
}
