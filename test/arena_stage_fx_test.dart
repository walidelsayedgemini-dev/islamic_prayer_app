import 'package:flutter_test/flutter_test.dart';

import 'package:islamic_prayer_app/widgets/games/gfx/arena_stage_fx.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reduced motion clears and suppresses arena shake and damage flash', () {
    final controller = ArenaStageFxController();
    addTearDown(controller.dispose);

    controller.emitDamage(const Offset(.5, .5), 10);
    expect(controller.shakeOffset, isNot(Offset.zero));
    expect(controller.damageFlash, greaterThan(0));

    controller.setReducedMotion(true);
    expect(controller.reducedMotion, isTrue);
    expect(controller.shakeOffset, Offset.zero);
    expect(controller.damageFlash, 0);

    controller.emitDamage(const Offset(.5, .5), 10);
    expect(controller.shakeOffset, Offset.zero);
    expect(controller.damageFlash, 0);
  });
}
