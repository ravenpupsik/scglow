import 'package:flutter/material.dart';

import '../app/app_services.dart';
import 'format.dart';
import 'organize.dart';
import 'strings.dart';
import 'theme/tokens.dart';

Future<void> showSleepTimer(BuildContext context) async {
  final player = AppScope.of(context).player;
  final timer = player.sleep;
  var minutes = 30;
  await glassDialog<void>(context, 'Sleep timer', (ctx) {
    final c = AgColors.of(ctx);
    return StatefulBuilder(
      builder: (ctx, set) => ListenableBuilder(
        listenable: Listenable.merge([timer, player]),
        builder: (ctx, _) {
          String tr(String label) => ctx.tr(label);
          final label = timer.afterTrack
              ? tr('End of this track')
              : timer.active
              ? formatDuration(timer.remaining)
              : '$minutes ${tr("min")}';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [c.accent.withValues(alpha: .15), c.glassHover],
                  ),
                  border: Border.all(color: c.rim),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bedtime_rounded, size: 32, color: c.accent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(
                              timer.active ? 'Pause scheduled' : 'Pause after',
                            ),
                            style: AgType.ui(12, c.ink2),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            label,
                            style: AgType.tnum(
                              timer.afterTrack ? 18 : 26,
                              c.ink,
                              weight: 650,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (timer.active)
                OutlinedButton.icon(
                  onPressed: timer.cancel,
                  icon: const Icon(Icons.timer_off_outlined),
                  label: Text(tr('Cancel timer')),
                )
              else ...[
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 4,
                  children: [
                    for (final value in [10, 15, 30, 45, 60, 90])
                      ChoiceChip(
                        label: Text('$value'),
                        backgroundColor: c.hover,
                        selectedColor: c.ink,
                        shape: const StadiumBorder(),
                        side: BorderSide(color: c.rim),
                        labelStyle: AgType.tnum(
                          13,
                          minutes == value ? c.bg : c.ink,
                        ),
                        selected: minutes == value,
                        showCheckmark: false,
                        onSelected: (_) => set(() => minutes = value),
                      ),
                  ],
                ),
                Slider(
                  value: minutes.toDouble(),
                  min: 1,
                  max: 120,
                  divisions: 119,
                  label: '$minutes ${tr("min")}',
                  activeColor: c.accent,
                  onChanged: (v) => set(() => minutes = v.round()),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.timer_outlined, size: 19),
                  label: Text(tr('Start timer')),
                  onPressed: () {
                    timer.start(Duration(minutes: minutes));
                    Navigator.pop(ctx);
                  },
                ),
                if (player.hasTrack)
                  TextButton(
                    onPressed: () {
                      timer.atTrackEnd();
                      Navigator.pop(ctx);
                    },
                    child: Text(tr('Pause at end of track')),
                  ),
              ],
              const SizedBox(height: 10),
              Text(
                tr(
                  'Only playback will pause. The timer also works in the tray.',
                ),
                textAlign: TextAlign.center,
                style: AgType.ui(12, c.ink2),
              ),
            ],
          );
        },
      ),
    );
  });
}

class TimerButton extends StatelessWidget {
  const TimerButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sleep = AppScope.of(context).player.sleep;
    return ListenableBuilder(
      listenable: sleep,
      builder: (ctx, _) => Tooltip(
        message: ctx.tr('Sleep timer'),
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: sleep.active
                ? AgColors.of(ctx).accent
                : AgColors.of(ctx).ink2,
          ),
          onPressed: () => showSleepTimer(ctx),
          icon: Icon(
            sleep.active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
            size: 17,
          ),
          label: Text(
            sleep.afterTrack
                ? ctx.tr('End of this track')
                : sleep.active
                ? formatDuration(sleep.remaining)
                : ctx.tr('Sleep timer'),
            style: AgType.tnum(
              12,
              sleep.active ? AgColors.of(ctx).ink : AgColors.of(ctx).ink2,
            ),
          ),
        ),
      ),
    );
  }
}
