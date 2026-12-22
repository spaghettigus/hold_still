import 'package:flutter/widgets.dart';

import 'look.dart';

/// How a card finds room for the line that shows once the answer is checked.
enum Room {
  /// It has none, so everything below moves down at once.
  none,

  /// The room is there from the start, empty.
  held,

  /// The room opens smoothly.
  glides,
}

/// A question with a line of feedback that shows once it is checked.
class AnswerCard extends StatelessWidget {
  const AnswerCard({
    required this.room,
    required this.checked,
    required this.onCheck,
    this.nextKey,
    super.key,
  });

  final Room room;
  final bool checked;
  final VoidCallback onCheck;
  final Key? nextKey;

  @override
  Widget build(BuildContext context) {
    final feedback = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        height: 46,
        child: AnimatedOpacity(
          opacity: checked ? 1 : 0,
          duration: Duration(milliseconds: room == Room.none ? 0 : 160),
          child: Text(
            'Right. The Moon’s pull makes the tides.',
            style: Look.text(17, color: Look.right),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'What makes the ocean rise and fall twice a day?',
          style: Look.text(21),
        ),
        const SizedBox(height: 12),
        Text('The Moon', style: Look.text(18, color: Look.soft)),
        const SizedBox(height: 12),
        switch (room) {
          Room.none => checked ? feedback : const SizedBox(),
          Room.held => feedback,
          Room.glides => AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: checked ? feedback : const SizedBox(width: double.infinity),
          ),
        },
        Row(
          children: [
            PushButton(label: 'Check', onTap: onCheck),
            const SizedBox(width: 14),
            PushButton(
              key: nextKey,
              label: 'Next',
              color: Look.gold,
              onTap: () {},
            ),
          ],
        ),
      ],
    );
  }
}
