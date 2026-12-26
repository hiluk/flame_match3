import 'package:bloc/bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'skin.dart';

/// Выбранный стиль. Переживает перезапуск игры, если есть хранилище,
/// иначе помнится до закрытия.
class SkinCubit extends Cubit<Skin> {
  SkinCubit([this._storage]) : super(_read(_storage));

  static const _key = 'match3.skin';

  final SharedPreferencesWithCache? _storage;

  static Future<SharedPreferencesWithCache> openStorage() =>
      SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: {_key},
        ),
      );

  static Skin _read(SharedPreferencesWithCache? storage) =>
      Skin.values.asNameMap()[storage?.getString(_key)] ?? Skin.soft;

  void select(Skin skin) {
    emit(skin);
    _storage?.setString(_key, skin.name).ignore();
  }
}
