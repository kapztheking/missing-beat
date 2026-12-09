/// Empty unless the build passes `--dart-define=GAME_API=https://host`.
const gameApi = String.fromEnvironment('GAME_API');

bool get gameApiEnabled => gameApi.trim().isNotEmpty;
