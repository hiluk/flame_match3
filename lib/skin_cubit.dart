import 'package:bloc/bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'skin.dart';

class SkinState {
  const SkinState({this.wins = 0, this.skin = Skin.soft});

  /// Все победы за всё время, не только подряд.
  final int wins;

  /// Стиль, который выбрал игрок.
  final Skin skin;

  bool isOpen(Skin skin) => wins >= skin.wins;

  /// Ближайший закрытый стиль, null, если открыты все.
  Skin? get next => Skin.values.where((skin) => !isOpen(skin)).firstOrNull;
}

/// Победы и выбранный стиль. Переживает перезапуск игры, если есть
/// хранилище, иначе помнит до закрытия.
class SkinCubit extends Cubit<SkinState> {
  SkinCubit([this._storage]) : super(_read(_storage));

  static const _winsKey = 'match3.wins', _skinKey = 'match3.skin';

  final SharedPreferencesWithCache? _storage;

  static Future<SharedPreferencesWithCache> openStorage() =>
      SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: {_winsKey, _skinKey},
        ),
      );

  static SkinState _read(SharedPreferencesWithCache? storage) {
    final state = SkinState(wins: storage?.getInt(_winsKey) ?? 0);
    final skin = Skin.values.asNameMap()[storage?.getString(_skinKey)];
    return skin != null && state.isOpen(skin)
        ? SkinState(wins: state.wins, skin: skin)
        : state;
  }

  /// Засчитывает победу и возвращает стиль, который она открыла.
  Skin? addWin() {
    final next = state.next;
    emit(SkinState(wins: state.wins + 1, skin: state.skin));
    _storage?.setInt(_winsKey, state.wins).ignore();
    return next != null && state.isOpen(next) ? next : null;
  }

  /// Закрытый стиль не включается.
  void select(Skin skin) {
    if (!state.isOpen(skin) || skin == state.skin) return;
    emit(SkinState(wins: state.wins, skin: skin));
    _storage?.setString(_skinKey, skin.name).ignore();
  }
}
