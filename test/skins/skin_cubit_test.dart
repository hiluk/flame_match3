import 'package:flame_match3/skins/skin.dart';
import 'package:flame_match3/skins/skin_cubit.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('без сохранённого выбора включается мягкое 3D', () async {
    expect(SkinCubit(GameStorage()).state, Skin.soft);
    expect(SkinCubit(await GameStorage.open()).state, Skin.soft);
  });

  test(
    'сохранённый стиль, которого больше нет, заменяется мягким 3D',
    () async {
      (await GameStorage.open()).saveSkin('flat');
      await pumpEventQueue();
      final storage = await GameStorage.open();
      expect(storage.skin, 'flat');
      expect(SkinCubit(storage).state, Skin.soft);
    },
  );

  test(
    'любой стиль можно выбрать сразу, и выбор переживает перезапуск',
    () async {
      for (final skin in Skin.values) {
        SkinCubit(await GameStorage.open()).select(skin);
        await pumpEventQueue();
        expect(SkinCubit(await GameStorage.open()).state, skin);
      }
    },
  );
}
