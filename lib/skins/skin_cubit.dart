import 'package:bloc/bloc.dart';

import '../storage/game_storage.dart';
import 'skin.dart';

/// Выбранный стиль.
class SkinCubit extends Cubit<Skin> {
  SkinCubit(this._storage)
    : super(Skin.values.asNameMap()[_storage.skin] ?? Skin.soft);

  final GameStorage _storage;

  void select(Skin skin) {
    emit(skin);
    _storage.saveSkin(skin.name);
  }
}
