import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/profile_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ProfileStore.resetForTests();
    await ProfileStore.ensureLoaded();
  });

  test('creates and switches named profiles on the same phone', () async {
    expect(ProfileStore.active.hasName, isFalse);
    final kapil = await ProfileStore.create('Kapil');
    expect(ProfileStore.active.displayName, 'Kapil');
    final maya = await ProfileStore.create('Maya');
    expect(ProfileStore.profiles.map((profile) => profile.displayName),
        containsAll(['Kapil', 'Maya']));
    await ProfileStore.switchTo(kapil.id);
    expect(ProfileStore.active.id, kapil.id);
    await ProfileStore.renameActive('Kapil K');
    expect(ProfileStore.active.displayName, 'Kapil K');
    await ProfileStore.switchTo(maya.id);
    expect(ProfileStore.active.displayName, 'Maya');
  });

  test('keeps personal high scores separate for each profile', () async {
    final kapil = await ProfileStore.create('Kapil');
    await ProfileStore.record('Rush', '300 pts', 300, level: 2);
    await ProfileStore.record('Hangman', '100 pts', 100, level: 1);
    expect(ProfileStore.active.bestRush, 300);
    expect(ProfileStore.active.bestHangman, 100);
    expect(ProfileStore.active.bestScore, 300);
    expect(ProfileStore.active.bestLevel, 2);

    await ProfileStore.create('Maya');
    await ProfileStore.record('Solo', '200 pts', 200, level: 3);
    expect(ProfileStore.active.bestSolo, 200);
    expect(ProfileStore.active.bestRush, 0);
    expect(ProfileStore.active.bestHangman, 0);

    await ProfileStore.switchTo(kapil.id);
    expect(ProfileStore.active.bestRush, 300);
    expect(ProfileStore.active.bestSolo, 0);
    expect(ProfileStore.active.bestHangman, 100);
  });

  test('records a new personal best only when the score improves', () async {
    await ProfileStore.create('Kapil');
    final first = await ProfileStore.record('Hangman', '100 pts', 100, level: 1);
    expect(first.newPersonalBest, isTrue);
    expect(first.modeBest, 100);
    final second = await ProfileStore.record('Hangman', '0 pts', 0, level: 1);
    expect(second.newPersonalBest, isFalse);
    expect(second.modeBest, 100);
    final third = await ProfileStore.record('Hangman', '250 pts', 250, level: 2);
    expect(third.newPersonalBest, isTrue);
    expect(third.modeBest, 250);
    expect(third.bestLevel, 2);
  });
}
