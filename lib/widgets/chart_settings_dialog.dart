import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/place.dart';
import '../providers/chart_provider.dart';
import '../services/place_service.dart';

const _labelColor = Color(0xFF8899AA);
const _valueColor = Color(0xFFDDEEFF);
const _accentColor = Color(0xFF7799BB);

/// Sets the chart's date, time and place. The date and time are what clocks
/// at the chosen place show, so changing the place keeps them as entered.
class ChartSettingsDialog extends ConsumerStatefulWidget {
  const ChartSettingsDialog({super.key});

  @override
  ConsumerState<ChartSettingsDialog> createState() =>
      _ChartSettingsDialogState();
}

class _ChartSettingsDialogState extends ConsumerState<ChartSettingsDialog> {
  // Range covered by the bundled ephemeris files.
  static final _firstDate = DateTime(1800);
  static final _lastDate = DateTime(2399, 12, 31);

  late DateTime _wallClock;
  late Place _place;
  bool _locating = false;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    final chart = ref.read(chartProvider);
    _place = chart.place;
    _wallClock = _place.toLocal(chart.utcTime);
  }

  void _setWallClock({DateTime? date, TimeOfDay? time}) {
    final d = date ?? _wallClock;
    // UTC here only means "no zone": the fields are read in _place's zone.
    setState(() => _wallClock = DateTime.utc(d.year, d.month, d.day,
        time?.hour ?? _wallClock.hour, time?.minute ?? _wallClock.minute));
  }

  Future<void> _pickDate() async {
    var initial = DateTime(_wallClock.year, _wallClock.month, _wallClock.day);
    if (initial.isBefore(_firstDate)) initial = _firstDate;
    if (initial.isAfter(_lastDate)) initial = _lastDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _firstDate,
      lastDate: _lastDate,
      // Typed entry would be month-first, which is easy to misread.
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (date != null && mounted) _setWallClock(date: date);
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_wallClock),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time != null && mounted) _setWallClock(time: time);
  }

  Future<void> _pickPlace() async {
    final place = await showDialog<Place>(
      context: context,
      builder: (_) => const PlaceSearchDialog(),
    );
    if (place != null && mounted) {
      setState(() {
        _place = place;
        _locationError = null;
      });
    }
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final place = await ref.read(placeServiceProvider).currentPlace();
      if (mounted) setState(() => _place = place);
    } on LocationUnavailable catch (e) {
      if (mounted) setState(() => _locationError = e.message);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final utc = _place.toUtc(_wallClock);
    final details = [
      if (_place.coordinates != null) _place.coordinates!,
      if (_place.timeZone != null) _place.timeZone!,
      'UTC ${DateFormat('d MMM yyyy HH:mm').format(utc)}',
    ];

    return AlertDialog(
      backgroundColor: const Color(0xFF1A2A3A),
      title: const Text('Date, time & place',
          style: TextStyle(color: Color(0xFFCCDDEE))),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Field(
              icon: Icons.calendar_today_outlined,
              label: 'Date',
              value: DateFormat('d MMMM yyyy').format(_wallClock),
              onTap: _pickDate,
            ),
            _Field(
              icon: Icons.schedule,
              label: 'Local time',
              value: DateFormat('HH:mm').format(_wallClock),
              onTap: _pickTime,
            ),
            _Field(
              icon: Icons.place_outlined,
              label: 'Place',
              value: _place.name,
              onTap: _locating ? null : _pickPlace,
            ),
            TextButton.icon(
              onPressed: _locating ? null : _useMyLocation,
              icon: const Icon(Icons.my_location, size: 16),
              label: Text(_locating ? 'Locating…' : 'Use my location'),
              style: TextButton.styleFrom(foregroundColor: _accentColor),
            ),
            if (_locationError != null)
              Text(_locationError!,
                  style:
                      const TextStyle(color: Color(0xFFFF9988), fontSize: 12)),
            const SizedBox(height: 8),
            Text(details.join('\n'),
                style: const TextStyle(color: _labelColor, fontSize: 11)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child:
              const Text('Cancel', style: TextStyle(color: Color(0xFF6688AA))),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF224466)),
          onPressed: _locating
              ? null
              : () {
                  ref.read(chartProvider.notifier).setChart(_wallClock, _place);
                  Navigator.pop(context);
                },
          child: const Text('Apply', style: TextStyle(color: Color(0xFFCCDDEE))),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _Field({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: _accentColor, size: 20),
      title: Text(label,
          style: const TextStyle(color: _labelColor, fontSize: 12)),
      subtitle: Text(value,
          style: const TextStyle(color: _valueColor, fontSize: 16)),
      onTap: onTap,
    );
  }
}

/// Offline city search. Pops with the chosen [Place].
class PlaceSearchDialog extends ConsumerStatefulWidget {
  const PlaceSearchDialog({super.key});

  @override
  ConsumerState<PlaceSearchDialog> createState() => _PlaceSearchDialogState();
}

class _PlaceSearchDialogState extends ConsumerState<PlaceSearchDialog> {
  late final Future<CityIndex> _cities = ref.read(placeServiceProvider).cities();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A2A3A),
      title: TextField(
        autofocus: true,
        style: const TextStyle(color: _valueColor, fontSize: 16),
        decoration: const InputDecoration(
          hintText: 'City, or lat, lon',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (q) => setState(() => _query = q),
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 280,
        child: FutureBuilder<CityIndex>(
          future: _cities,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Could not load the city list.'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (_query.trim().isEmpty) return const SizedBox.shrink();
            final results = snapshot.data!.search(_query);
            if (results.isEmpty) {
              return const Center(
                child: Text(
                  'No match. Try a larger town nearby, or coordinates such as '
                  '41.9, 12.5',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _labelColor),
                ),
              );
            }
            return ListView.builder(
              itemCount: results.length,
              itemBuilder: (context, i) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(results[i].name,
                    style: const TextStyle(color: _valueColor, fontSize: 14)),
                subtitle: Text(results[i].timeZone ?? '',
                    style: const TextStyle(color: _labelColor, fontSize: 11)),
                onTap: () => Navigator.pop(context, results[i]),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child:
              const Text('Cancel', style: TextStyle(color: Color(0xFF6688AA))),
        ),
      ],
    );
  }
}
