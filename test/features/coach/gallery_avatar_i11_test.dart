import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  test('I11: reordenar la galería actualiza coverPhotoUrl sin alterar avatarUrl', () async {
    final f = Fixture();
    final initial = (await f.coachProfiles.getCoachProfile(carlosCoach))!;

    const identityAvatar = 'local://media/avatars/identidad-carlos.jpg';
    await f.coachProfiles.updateCoachProfile(
      initial.copyWith(avatarUrl: identityAvatar),
    );

    final reorderedOrder = [
      initial.gallery[1],
      initial.gallery[0],
      ...initial.gallery.skip(2),
    ];
    final after = await f.coachProfiles.reorderGallery(
      coachId: carlosCoach,
      orderedUrls: reorderedOrder,
    );

    expect(after.gallery.first, initial.gallery[1]);
    expect(after.coverPhotoUrl, initial.gallery[1]);
    expect(after.avatarUrl, identityAvatar);
  });
}
