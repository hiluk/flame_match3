import 'package:flame/game.dart';

import '../leaderboard/leaderboard_panel.dart';
import 'match3_game.dart';

/// Слои таблицы лидеров поверх сцены. Нарисованы виджетами, а не в сцене:
/// здесь нужны ввод имени и прокрутка.
final leaderboardOverlays = <String, OverlayWidgetBuilder<Match3Game>>{
  Match3Game.leaderboardOverlay: (_, game) => LeaderboardPanel(
    skin: game.shownSkin.value,
    cubit: game.leaderboard!,
    onClose: () => game.overlays.remove(Match3Game.leaderboardOverlay),
  ),
  Match3Game.nameOverlay: (_, game) => NamePanel(
    skin: game.shownSkin.value,
    onSubmit: (name) {
      game.leaderboard!.rename(name);
      game.overlays.remove(Match3Game.nameOverlay);
    },
    onSkip: () => game.overlays.remove(Match3Game.nameOverlay),
  ),
};
