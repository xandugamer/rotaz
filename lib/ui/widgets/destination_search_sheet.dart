import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/nav_models.dart';
import '../../state/navigation_controller.dart';
import '../theme/rotaz_theme.dart';

enum SearchIntent {
  navigate,
  setHome,
  setWork,
}

class DestinationSearchSheet extends StatefulWidget {
  const DestinationSearchSheet({
    super.key,
    required this.controller,
    this.intent = SearchIntent.navigate,
    this.initialQuery = '',
  });

  final NavigationController controller;
  final SearchIntent intent;
  final String initialQuery;

  @override
  State<DestinationSearchSheet> createState() => _DestinationSearchSheetState();
}

class _DestinationSearchSheetState extends State<DestinationSearchSheet> {
  late final TextEditingController _textController;
  Timer? _debounce;
  List<PlaceResult> _results = const [];
  bool _isSearching = false;
  String _lastQuery = '';

  static const _quickPois = [
    (Icons.local_gas_station_rounded, 'Posto', 'posto de combustível'),
    (Icons.local_pharmacy_rounded, 'Farmácia', 'farmácia'),
    (Icons.local_parking_rounded, 'Estacionamento', 'estacionamento'),
    (Icons.restaurant_rounded, 'Restaurante', 'restaurante'),
    (Icons.local_hospital_rounded, 'Hospital', 'hospital'),
  ];

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().length >= 2) {
      _runSearch(widget.initialQuery.trim());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _textController.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      setState(() {
        _results = const [];
        _isSearching = false;
        _lastQuery = q;
      });
      return;
    }

    setState(() => _isSearching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final hits = await widget.controller.searchPlaces(q);
    if (!mounted || _textController.text.trim() != q) return;
    setState(() {
      _results = hits;
      _isSearching = false;
      _lastQuery = q;
    });
  }

  void _pickPlace(PlaceResult place) {
    Navigator.of(context).pop();
    switch (widget.intent) {
      case SearchIntent.setHome:
        widget.controller.saveAsHome(place);
        break;
      case SearchIntent.setWork:
        widget.controller.saveAsWork(place);
        break;
      case SearchIntent.navigate:
        widget.controller.planRouteTo(place);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.intent) {
      SearchIntent.setHome => 'Definir endereço de Casa',
      SearchIntent.setWork => 'Definir endereço do Trabalho',
      SearchIntent.navigate => 'Para onde vamos?',
    };
    final recents = widget.controller.recentPlaces;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      builder: (_, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0C1526),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _textController,
                      autofocus: true,
                      onChanged: _onChanged,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Rua, número, bairro, lugar ou cidade...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: RotaZTheme.brandCyan,
                        ),
                        suffixIcon: _textController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _textController.clear();
                                  _onChanged('');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (widget.intent == SearchIntent.navigate) ...[
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _quickPois.map((poi) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.08),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                                avatar: Icon(
                                  poi.$1,
                                  size: 16,
                                  color: RotaZTheme.brandCyan,
                                ),
                                label: Text(
                                  poi.$2,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: () {
                                  _textController.text = poi.$3;
                                  _onChanged(poi.$3);
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: _isSearching
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: RotaZTheme.brandCyan,
                        ),
                      )
                    : ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        children: [
                          if (_lastQuery.length >= 2) ...[
                            _ListLabel(
                              text: _results.isEmpty
                                  ? 'Nenhum local encontrado'
                                  : 'Resultados próximos',
                            ),
                            ..._results.map(
                              (p) => _PlaceRow(
                                place: p,
                                icon: Icons.location_on_rounded,
                                onTap: () => _pickPlace(p),
                              ),
                            ),
                          ] else ...[
                            if (widget.intent == SearchIntent.navigate) ...[
                              const _ListLabel(text: 'Atalhos salvos'),
                              _ShortcutTile(
                                icon: Icons.home_rounded,
                                title: 'Casa',
                                subtitle: widget.controller.homePlace?.name ??
                                    'Toque para definir endereço',
                                onTap: () {
                                  final home = widget.controller.homePlace;
                                  if (home != null) {
                                    _pickPlace(home);
                                  } else {
                                    Navigator.of(context).pop();
                                    showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => DestinationSearchSheet(
                                        controller: widget.controller,
                                        intent: SearchIntent.setHome,
                                      ),
                                    );
                                  }
                                },
                              ),
                              _ShortcutTile(
                                icon: Icons.work_rounded,
                                title: 'Trabalho',
                                subtitle: widget.controller.workPlace?.name ??
                                    'Toque para definir endereço',
                                onTap: () {
                                  final work = widget.controller.workPlace;
                                  if (work != null) {
                                    _pickPlace(work);
                                  } else {
                                    Navigator.of(context).pop();
                                    showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => DestinationSearchSheet(
                                        controller: widget.controller,
                                        intent: SearchIntent.setWork,
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (recents.isNotEmpty) ...[
                              const _ListLabel(text: 'Recentes'),
                              ...recents.map(
                                (p) => _PlaceRow(
                                  place: p,
                                  icon: Icons.history_rounded,
                                  onTap: () => _pickPlace(p),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ListLabel extends StatelessWidget {
  const _ListLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: Colors.white.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: CircleAvatar(
            backgroundColor: RotaZTheme.brandCyan.withValues(alpha: 0.16),
            child: Icon(icon, color: RotaZTheme.brandCyan, size: 20),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: Colors.white.withValues(alpha: 0.45),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.place,
    required this.icon,
    required this.onTap,
  });

  final PlaceResult place;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: CircleAvatar(
            backgroundColor: RotaZTheme.routePrimary.withValues(alpha: 0.2),
            child: Icon(icon, color: RotaZTheme.brandCyan, size: 19),
          ),
          title: Text(
            place.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
          subtitle: place.subtitle.isNotEmpty
              ? Text(
                  place.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.62),
                  ),
                )
              : null,
          trailing: const Icon(
            Icons.directions_rounded,
            color: RotaZTheme.brandCyan,
            size: 20,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
