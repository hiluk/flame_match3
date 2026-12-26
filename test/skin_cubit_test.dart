import 'package:flame_match3/skin.dart';
import 'package:flame_match3/skin_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('каждый стиль открывается ровно один раз на своём пороге', () {
    final cubit = SkinCubit();
    expect(Skin.values.where(cubit.state.isOpen), [Skin.soft]);
    expect(
      [for (var i = 0; i < 8; i++) cubit.addWin()],
      [Skin.glass, null, Skin.flat, null, null, Skin.paper, null, null],
    );
    expect(cubit.state.next, isNull);
  });

  test('закрытый стиль нельзя выбрать', () {
    final cubit = SkinCubit()
      ..addWin()
      ..select(Skin.paper);
    expect(cubit.state.skin, Skin.soft);
    cubit.select(Skin.glass);
    expect(cubit.state.skin, Skin.glass);
  });

  test('победы и стиль переживают перезапуск', () async {
    SkinCubit(await SkinCubit.openStorage())
      ..addWin()
      ..addWin()
      ..select(Skin.glass);
    await pumpEventQueue();
    final restored = SkinCubit(await SkinCubit.openStorage());
    expect(restored.state.wins, 2);
    expect(restored.state.skin, Skin.glass);
  });

  test('слово «победа» склоняется', () {
    expect([1, 2, 5, 11, 21, 22].map(winsText), [
      '1 победа',
      '2 победы',
      '5 побед',
      '11 побед',
      '21 победа',
      '22 победы',
    ]);
  });
}
