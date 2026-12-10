import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/presentation/alarm_options_fields.dart';
import '../../../core/presentation/providers.dart';
import '../../../core/presentation/widgets.dart';
import '../application/application.dart';
import '../domain/alarm.dart';

class AlarmEditor extends ConsumerStatefulWidget {
  const AlarmEditor({super.key, required this.snapshot, this.alarm});
  final AlarmSnapshot snapshot;
  final Alarm? alarm;
  @override
  ConsumerState<AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends ConsumerState<AlarmEditor> {
  final _form = GlobalKey<FormState>();
  final _optionsController = ExpansibleController();
  late final TextEditingController _label;
  late final TextEditingController _zone;
  late final AlarmOptionsDraft _options;
  late TimeOfDay _time;
  late Set<int> _weekdays;
  late bool _repeats;
  late DateTime _date;
  bool _dateExplicit = false;
  bool _enabled = true;
  bool _busy = false;
  String? _recurrenceError;

  @override
  void initState() {
    super.initState();
    final alarm = widget.alarm;
    _label = TextEditingController(text: alarm?.label ?? '');
    _zone = TextEditingController(text: alarm?.recurrence.timeZone ?? 'local');
    _time = TimeOfDay(
      hour: alarm?.recurrence.hour ?? 7,
      minute: alarm?.recurrence.minute ?? 0,
    );
    _weekdays = {...?alarm?.recurrence.weekdays};
    _repeats = alarm != null && alarm.recurrence.oneShotDate == null;
    _date = alarm?.recurrence.oneShotDate ?? _nextDate();
    _dateExplicit = alarm?.recurrence.oneShotDate != null;
    _enabled = alarm?.enabled ?? true;
    _options = AlarmOptionsDraft.fromOverrides(
      alarm?.overrides ?? AlarmOverrides(),
      widget.snapshot.settings,
    );
  }

  tz.TZDateTime _zonedNow() {
    final name = _zone.text.trim();
    return tz.TZDateTime.from(
      ref.read(alarmServiceProvider).clock(),
      tz.getLocation(
        name == 'local' || name == 'system' ? widget.snapshot.timeZone : name,
      ),
    );
  }

  DateTime _nextDate() {
    final now = _zonedNow();
    final candidate = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day,
      _time.hour,
      _time.minute,
    );
    final next = candidate.isAfter(now)
        ? candidate
        : tz.TZDateTime(
            now.location,
            now.year,
            now.month,
            now.day + 1,
            _time.hour,
            _time.minute,
          );
    return DateTime(next.year, next.month, next.day);
  }

  @override
  void dispose() {
    _optionsController.dispose();
    _label.dispose();
    _zone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      _optionsController.expand();
      return;
    }
    if (_repeats && _weekdays.isEmpty) {
      setState(() => _recurrenceError = 'Choose at least one weekday.');
      return;
    }
    if (!_repeats) {
      if (!_dateExplicit) _date = _nextDate();
      final now = _zonedNow();
      final at = tz.TZDateTime(
        now.location,
        _date.year,
        _date.month,
        _date.day,
        _time.hour,
        _time.minute,
      );
      if (_enabled && !at.isAfter(now)) {
        setState(() => _recurrenceError = 'Choose a future date or time.');
        return;
      }
    }
    setState(() => _busy = true);
    final alarm = Alarm(
      id: widget.alarm?.id ?? newEntityId('alarm'),
      label: _label.text.trim(),
      enabled: _enabled,
      recurrence: AlarmRecurrence(
        hour: _time.hour,
        minute: _time.minute,
        timeZone: _zone.text.trim(),
        weekdays: _repeats ? _weekdays : const [],
        oneShotDate: _repeats ? null : _date,
      ),
      overrides: _options.toOverrides(),
    );
    final saved = await performAction(
      context,
      () => ref.read(alarmServiceProvider).saveAlarm(alarm),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmRemoval(
      context,
      title: 'Delete alarm?',
      message: 'Remove this alarm?',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final deleted = await performAction(
      context,
      () => ref.read(alarmServiceProvider).deleteAlarm(widget.alarm!.id),
    );
    if (!mounted) return;
    if (deleted) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.alarm == null ? 'New alarm' : 'Edit alarm'),
      actions: [
        if (widget.alarm case final alarm?)
          PopupMenuButton<String>(
            tooltip:
                'Options for ${alarm.label.isEmpty ? 'alarm' : alarm.label}',
            enabled: !_busy,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'reselect',
                child: Text('Shuffle next sound'),
              ),
            ],
            onSelected: (_) => performAction(
              context,
              () => ref.read(alarmServiceProvider).reselectSound(alarm.id),
              success: 'Next sound updated',
            ),
          ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: FilledButton.icon(
          key: const ValueKey('save-alarm'),
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check),
          label: const Text('Save alarm'),
        ),
      ),
    ),
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: _busy
                  ? null
                  : () async {
                      final time = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (time == null || !mounted) return;
                      setState(() {
                        _time = time;
                        _recurrenceError = null;
                        if (!_dateExplicit) {
                          try {
                            _date = _nextDate();
                          } on tz.LocationNotFoundException {
                            /* Zone field validates on save. */
                          }
                        }
                      });
                    },
              child: Semantics(
                button: true,
                label: 'Change alarm time',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Text(
                        clockText(_time.hour, _time.minute),
                        style: Theme.of(context).textTheme.displayLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _label,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Alarm label',
              prefixIcon: Icon(Icons.edit_outlined),
            ),
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Once')),
              ButtonSegment(value: true, label: Text('Repeating')),
            ],
            selected: {_repeats},
            onSelectionChanged: (value) => setState(() {
              _repeats = value.single;
              if (_repeats && _weekdays.isEmpty) _weekdays = {1, 2, 3, 4, 5};
              _recurrenceError = null;
            }),
          ),
          const SizedBox(height: 12),
          if (_repeats)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var day = 1; day <= 7; day++)
                  FilterChip(
                    label: Text(
                      const [
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ][day - 1],
                    ),
                    selected: _weekdays.contains(day),
                    onSelected: (selected) => setState(() {
                      selected ? _weekdays.add(day) : _weekdays.remove(day);
                      _recurrenceError = null;
                    }),
                  ),
              ],
            )
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(dateText(_date)),
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                final now = _zonedNow();
                final today = DateTime(now.year, now.month, now.day);
                final date = await showDatePicker(
                  context: context,
                  initialDate: _date.isBefore(today) ? today : _date,
                  firstDate: today,
                  lastDate: DateTime(today.year + 10),
                );
                if (date != null && mounted) {
                  setState(() {
                    _date = date;
                    _dateExplicit = true;
                    _recurrenceError = null;
                  });
                }
              },
            ),
          if (_recurrenceError != null)
            Text(
              _recurrenceError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          ExpansionTile(
            controller: _optionsController,
            maintainState: true,
            title: const Text('Sound & options'),
            tilePadding: EdgeInsets.zero,
            children: [
              AlarmOptionsFields(draft: _options, snapshot: widget.snapshot),
              TextFormField(
                controller: _zone,
                decoration: const InputDecoration(
                  labelText: 'Time zone',
                  helperText:
                      '“local” follows your device, or enter an IANA zone.',
                  hintText: 'Europe/Bucharest',
                ),
                validator: (value) {
                  final zone = value?.trim() ?? '';
                  if (zone == 'local' || zone == 'system') return null;
                  try {
                    tz.getLocation(zone);
                    return null;
                  } on tz.LocationNotFoundException {
                    return 'Use “local” or a valid IANA time zone';
                  }
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Alarm enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
              ),
            ],
          ),
          if (widget.alarm != null) ...[
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete alarm'),
            ),
          ],
        ],
      ),
    ),
  );
}
