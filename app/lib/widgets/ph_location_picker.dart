import 'package:flutter/material.dart';

import '../core/ph_locations.dart';

T? _firstOrNull<T>(List<T> items, bool Function(T) test) {
  for (final item in items) {
    if (test(item)) return item;
  }
  return null;
}

/// Cascading Region -> Province -> City picker backed by the bundled PSGC
/// asset. Location is optional, so every step may be left blank.
class PhLocationPicker extends StatefulWidget {
  final PhLocation value;
  final ValueChanged<PhLocation> onChanged;

  const PhLocationPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  State<PhLocationPicker> createState() => _PhLocationPickerState();
}

class _PhLocationPickerState extends State<PhLocationPicker> {
  // Hoisted out of build(). PhLocations.load() is async, so calling it inline
  // produced a brand-new Future on every rebuild; FutureBuilder.didUpdateWidget
  // then saw a changed future, reset to waiting and flashed the whole location
  // card back to a spinner. Holding the Future in State keeps its identity
  // stable so the cache actually helps.
  late final Future<List<PhRegion>> _regions = PhLocations.load();

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final onChanged = widget.onChanged;
    return FutureBuilder<List<PhRegion>>(
      future: _regions,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          );
        }
        final regions = snap.data!;
        final region = _firstOrNull(regions, (r) => r.name == value.region);
        final provinces = region?.provinces ?? const <PhProvince>[];
        final province = _firstOrNull(
          provinces,
          (p) => p.name == value.province,
        );
        final cities = province?.cities ?? const <String>[];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: region?.name,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Region',
                prefixIcon: Icon(Icons.map_outlined),
              ),
              items: regions
                  .map(
                    (r) => DropdownMenuItem(value: r.name, child: Text(r.name)),
                  )
                  .toList(),
              onChanged: (v) => onChanged(PhLocation(region: v ?? '')),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('province-${value.region}'),
              initialValue: province?.name,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Province',
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
              items: provinces
                  .map(
                    (p) => DropdownMenuItem(value: p.name, child: Text(p.name)),
                  )
                  .toList(),
              onChanged: region == null
                  ? null
                  : (v) =>
                        onChanged(value.copyWith(province: v ?? '', city: '')),
            ),
            const SizedBox(height: 12),
            if (cities.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey('city-${value.province}'),
                initialValue: cities.contains(value.city) ? value.city : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'City / Municipality',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
                items: cities
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: province == null
                    ? null
                    : (v) => onChanged(value.copyWith(city: v ?? '')),
              )
            else
              TextFormField(
                enabled: province != null,
                initialValue: value.city,
                decoration: const InputDecoration(
                  labelText: 'City / Municipality',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
                onChanged: (v) => onChanged(value.copyWith(city: v)),
              ),
            if (!value.isEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => onChanged(const PhLocation()),
                  icon: const Icon(Icons.clear, size: 18),
                  label: const Text('Clear location'),
                ),
              ),
          ],
        );
      },
    );
  }
}
