import 'package:byahe_ui/byahe_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Why the automatic check stopped, in plain words. Same codes as
/// `kyc_private.staff_reasons` and `core.kyc_save_face_check`.
String faceReasonText(String code) => switch (code) {
  'off' => 'The automatic check is off',
  'score' => 'The face score is not high enough to pass',
  'same' => 'The pictures inside the live selfie may not be one person',
  'steps' => 'A live step was skipped or not clear',
  'colors' => 'The screen color did not show clearly on the face or eyes',
  'photo' => 'The ID photo may be blurry or too dark, or was not checked',
  'name' => 'The name on the ID was not read or does not match',
  'age' => 'The age was not read or is under 18',
  'expired' => 'The ID looks expired',
  'id_number' => 'The ID number was not read, or another account uses it',
  'sent_back' => 'Staff sent a paper back as suspicious, or without a reason',
  'ban' => 'This person or number has a ban',
  'number' => 'This number had another account or deletion',
  'no_face_id' => 'No clear face on the ID photo',
  'no_face_selfie' => 'No clear single face in the selfie',
  'mismatch' => 'The faces look different',
  'tries' => 'Too many failed tries today, so staff decide',
  _ => code,
};

/// The face check of one person, for the reviewer. [face] is the `face`
/// object of the review queue.
class FaceCheckCard extends StatelessWidget {
  const FaceCheckCard({required this.face, super.key});

  final Map<String, dynamic> face;

  @override
  Widget build(BuildContext context) {
    final score = face['score'] as num?;
    final reasons = (face['reasons'] as List<dynamic>? ?? const [])
        .cast<String>();
    final passed = face['result'] == 'pass';
    return BCard(
      key: const Key('face-check'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  score == null
                      ? 'No face score'
                      : 'Face score ${score.toStringAsFixed(2)}',
                  style: context.bText(15, weight: FontWeight.w800),
                ),
              ),
              Tag(
                passed ? 'Passed' : 'Your decision',
                background: passed ? context.colors.okBg : context.colors.cream,
                foreground: passed
                    ? context.colors.okText
                    : context.colors.orangeText,
                size: 10,
              ),
            ],
          ),
          const SizedBox(height: BSpace.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _color(context, 'on the face', 'color_face', 'face_follows'),
              _color(context, 'in the eyes', 'color_eyes', 'eyes_follow'),
            ],
          ),
          for (final r in reasons)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '• ${faceReasonText(r)}',
                style: context.bText(12, color: context.colors.s600),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'The score helps you. It does not prove that the ID is real.',
            style: context.bText(11, color: context.colors.s500),
          ),
        ],
      ),
    );
  }

  Widget _color(BuildContext context, String where, String key, String ok) {
    final value = face[key] as num?;
    final good = face[ok] == true;
    return Tag(
      value == null
          ? 'Screen color $where: not seen'
          : 'Screen color $where: ${good ? 'yes' : 'no'} '
                '(${value.toStringAsFixed(2)})',
      background: good ? context.colors.okBg : context.colors.cream,
      foreground: good ? context.colors.okText : context.colors.orangeText,
      size: 10,
    );
  }
}
