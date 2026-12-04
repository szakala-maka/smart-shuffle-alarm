import 'package:material_ui/material_ui.dart';

import '../../features/alarms/application/application.dart';
import '../../features/alarms/domain/alarm.dart';
import '../../features/audio/domain/shuffle_engine.dart';
import 'widgets.dart';

const shuffleModeLabels = {
  ShuffleMode.random: 'Completely random',
  ShuffleMode.noRepeat: 'No repeats · shuffled bag',
  ShuffleMode.sequential: 'Sequential',
  ShuffleMode.weighted: 'Weighted random',
  ShuffleMode.daily: 'Daily pick',
  ShuffleMode.smart: 'Smart shuffle',
};
const shuffleFrequencyLabels = {
  ShuffleFrequency.ring: 'Every ring',
  ShuffleFrequency.day: 'Every day',
  ShuffleFrequency.snooze: 'Every snooze',
  ShuffleFrequency.dismiss: 'Every dismiss',
  ShuffleFrequency.activations: 'Every N activations',
  ShuffleFrequency.manual: 'Manual',
};

/// Mutable form state; nulls are retained until the user explicitly overrides.
class AlarmOptionsDraft {
  AlarmOptionsDraft.fromOverrides(AlarmOverrides value, AlarmSettings global)
    : inheritable = true,
      snooze = value.snoozeEnabled,
      minutes = value.snoozeMinutes,
      vibration = value.vibration,
      shuffle = value.shuffle,
      effectiveShuffle = value.shuffle ?? global.shuffle,
      soundChoice = value.collectionId != null
          ? 'collection:${value.collectionId}'
          : value.soundIds == null
          ? 'inherit'
          : value.soundIds!.isEmpty
          ? 'fallback'
          : 'direct',
      selectedSounds = {...?value.soundIds};

  AlarmOptionsDraft.fromSettings(AlarmSettings value)
    : inheritable = false,
      snooze = value.snoozeEnabled,
      minutes = value.snoozeMinutes,
      vibration = value.vibration,
      shuffle = value.shuffle,
      effectiveShuffle = value.shuffle,
      soundChoice = value.collectionId != null
          ? 'collection:${value.collectionId}'
          : value.soundIds.isEmpty
          ? 'fallback'
          : 'direct',
      selectedSounds = {...value.soundIds};

  final bool inheritable;
  bool? snooze;
  int? minutes;
  bool? vibration;
  ShuffleConfig? shuffle;
  ShuffleConfig effectiveShuffle;
  String soundChoice;
  Set<String> selectedSounds;

  AlarmOverrides toOverrides() => AlarmOverrides(
    snoozeEnabled: snooze,
    snoozeMinutes: minutes,
    vibration: vibration,
    shuffle: shuffle,
    soundIds: soundChoice == 'inherit' || soundChoice.startsWith('collection:')
        ? null
        : soundChoice == 'direct'
        ? selectedSounds
        : const [],
    collectionId: soundChoice.startsWith('collection:')
        ? soundChoice.substring(11)
        : null,
  );

  AlarmSettings toSettings() => AlarmSettings(
    snoozeEnabled: snooze!,
    snoozeMinutes: minutes!,
    vibration: vibration!,
    shuffle: shuffle!,
    soundIds: soundChoice == 'direct' ? selectedSounds : const [],
    collectionId: soundChoice.startsWith('collection:')
        ? soundChoice.substring(11)
        : null,
  );
}

class AlarmOptionsFields extends StatefulWidget {
  const AlarmOptionsFields({
    super.key,
    required this.draft,
    required this.snapshot,
  });
  final AlarmOptionsDraft draft;
  final AlarmSnapshot snapshot;
  @override
  State<AlarmOptionsFields> createState() => _AlarmOptionsFieldsState();
}

class _AlarmOptionsFieldsState extends State<AlarmOptionsFields> {
  AlarmOptionsDraft get draft => widget.draft;

  Widget _booleanField(
    String label,
    bool? value,
    ValueChanged<bool?> changed,
  ) => DropdownButtonFormField<String>(
    initialValue: value == null
        ? 'inherit'
        : value
        ? 'on'
        : 'off',
    decoration: InputDecoration(labelText: label),
    items: [
      if (draft.inheritable)
        const DropdownMenuItem(
          value: 'inherit',
          child: Text('Use global setting'),
        ),
      const DropdownMenuItem(value: 'on', child: Text('On')),
      const DropdownMenuItem(value: 'off', child: Text('Off')),
    ],
    onChanged: (value) =>
        setState(() => changed(value == 'inherit' ? null : value == 'on')),
  );

  void _updateShuffle({
    ShuffleMode? mode,
    ShuffleFrequency? frequency,
    int? everyN,
  }) {
    final old = draft.effectiveShuffle;
    draft.effectiveShuffle = ShuffleConfig(
      mode: mode ?? old.mode,
      frequency: frequency ?? old.frequency,
      everyN: everyN ?? old.everyN,
      recencyHalfLife: old.recencyHalfLife,
      preventImmediateRepeat: old.preventImmediateRepeat,
    );
    draft.shuffle = draft.effectiveShuffle;
  }

  @override
  Widget build(BuildContext context) {
    final collectionChoices = {
      for (final collection in widget.snapshot.collections)
        'collection:${collection.id}': collection.name,
    };
    if (draft.soundChoice.startsWith('collection:') &&
        !collectionChoices.containsKey(draft.soundChoice)) {
      collectionChoices[draft.soundChoice] =
          'Removed collection · fallback sound';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading('Snooze & vibration'),
        _booleanField('Snooze', draft.snooze, (value) => draft.snooze = value),
        const SizedBox(height: 16),
        if (draft.inheritable)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use global snooze duration'),
            subtitle: Text('${widget.snapshot.settings.snoozeMinutes} minutes'),
            value: draft.minutes == null,
            onChanged: (inherit) => setState(
              () => draft.minutes = inherit
                  ? null
                  : widget.snapshot.settings.snoozeMinutes,
            ),
          ),
        if (draft.minutes != null) ...[
          TextFormField(
            key: const ValueKey('snooze-minutes'),
            initialValue: '${draft.minutes}',
            decoration: const InputDecoration(
              labelText: 'Snooze minutes',
              helperText: '1–1440 minutes',
            ),
            keyboardType: TextInputType.number,
            validator: (value) {
              final n = int.tryParse(value ?? '');
              return n == null || n < 1 || n > 1440
                  ? 'Enter 1–1440 minutes'
                  : null;
            },
            onChanged: (value) {
              final minutes = int.tryParse(value);
              if (minutes != null && minutes >= 1 && minutes <= 1440) {
                draft.minutes = minutes;
              }
            },
          ),
          const SizedBox(height: 16),
        ],
        _booleanField(
          'Vibration',
          draft.vibration,
          (value) => draft.vibration = value,
        ),
        if (widget.snapshot.nativeStatus['perAlarmVibrationSupported'] == false)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'iOS controls vibration in system settings. This preference cannot override it.',
            ),
          ),
        const SectionHeading(
          'Wake-up sounds',
          subtitle: 'A bundled alarm is always kept as a fallback.',
        ),
        DropdownButtonFormField<String>(
          key: const ValueKey('sound-selection'),
          initialValue: draft.soundChoice,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Sound source'),
          items: [
            if (draft.inheritable)
              const DropdownMenuItem(
                value: 'inherit',
                child: Text('Use global sounds'),
              ),
            const DropdownMenuItem(
              value: 'fallback',
              child: Text('Fallback sound only'),
            ),
            const DropdownMenuItem(
              value: 'direct',
              child: Text('Choose sounds'),
            ),
            for (final entry in collectionChoices.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() => draft.soundChoice = value!),
        ),
        if (draft.soundChoice == 'direct') ...[
          for (final sound in widget.snapshot.sounds)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(sound.name),
              subtitle: sound.available
                  ? null
                  : const Text('Unavailable · fallback will play'),
              value: draft.selectedSounds.contains(sound.id),
              onChanged: (selected) => setState(() {
                if (selected!) {
                  draft.selectedSounds.add(sound.id);
                } else {
                  draft.selectedSounds.remove(sound.id);
                }
              }),
            ),
          if (draft.selectedSounds.isEmpty)
            const Text('No sounds selected. The fallback sound will play.'),
        ],
        const SectionHeading('Make every morning different'),
        if (draft.inheritable)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use global shuffle rules'),
            subtitle: Text(
              shuffleModeLabels[widget.snapshot.settings.shuffle.mode]!,
            ),
            value: draft.shuffle == null,
            onChanged: (inherit) => setState(
              () => draft.shuffle = inherit ? null : draft.effectiveShuffle,
            ),
          ),
        if (draft.shuffle != null) ...[
          DropdownButtonFormField<ShuffleMode>(
            key: const ValueKey('shuffle-mode'),
            initialValue: draft.effectiveShuffle.mode,
            decoration: const InputDecoration(labelText: 'Shuffle mode'),
            isExpanded: true,
            items: [
              for (final mode in ShuffleMode.values)
                DropdownMenuItem(
                  value: mode,
                  child: Text(shuffleModeLabels[mode]!),
                ),
            ],
            onChanged: (mode) => setState(() => _updateShuffle(mode: mode)),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ShuffleFrequency>(
            key: const ValueKey('shuffle-frequency'),
            initialValue: draft.effectiveShuffle.frequency,
            decoration: const InputDecoration(labelText: 'Change sound'),
            isExpanded: true,
            items: [
              for (final frequency in ShuffleFrequency.values)
                DropdownMenuItem(
                  value: frequency,
                  child: Text(shuffleFrequencyLabels[frequency]!),
                ),
            ],
            onChanged: (frequency) =>
                setState(() => _updateShuffle(frequency: frequency)),
          ),
          if (draft.effectiveShuffle.frequency ==
              ShuffleFrequency.activations) ...[
            const SizedBox(height: 16),
            TextFormField(
              initialValue: '${draft.effectiveShuffle.everyN}',
              decoration: const InputDecoration(
                labelText: 'Number of activations',
              ),
              keyboardType: TextInputType.number,
              validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1
                  ? 'Enter a positive whole number'
                  : null,
              onChanged: (value) {
                final n = int.tryParse(value);
                if (n != null && n > 0) _updateShuffle(everyN: n);
              },
            ),
          ],
          if (draft.effectiveShuffle.mode == ShuffleMode.smart)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Favors higher weights and sounds you haven’t heard recently, while avoiding an immediate repeat.',
              ),
            ),
          if (draft.effectiveShuffle.frequency == ShuffleFrequency.manual)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Keeps the current selection until you explicitly pick a different sound.',
              ),
            ),
        ],
        if (widget.snapshot.nativeStatus['platform'] == 'ios')
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: NoticeCard(
              message: 'iOS uses sounds chosen ahead of time. Changes after dismiss or every N activations need the app to reopen; snoozes use preplanned sounds. Open the app regularly to renew the schedule.',
            ),
          ),
      ],
    );
  }
}
