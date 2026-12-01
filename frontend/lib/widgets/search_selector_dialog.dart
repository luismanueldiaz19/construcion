import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../models/proveedor.dart';

class SearchSelectorDialog extends StatefulWidget {
  final String title;
  final List<dynamic> items;
  final String Function(dynamic) displayMapper;
  final String? Function(dynamic)? subtitleMapper;

  final VoidCallback? onAdd;

  const SearchSelectorDialog({
    super.key,
    required this.title,
    required this.items,
    required this.displayMapper,
    this.subtitleMapper,
    this.onAdd,
  });

  @override
  State<SearchSelectorDialog> createState() => _SearchSelectorDialogState();
}

class _SearchSelectorDialogState extends State<SearchSelectorDialog> {
  late List<dynamic> _filteredItems;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filteredItems = List.from(widget.items);
  }

  void _filter(String query) {
    setState(() {
      _filteredItems = widget.items.where((item) {
        final text = widget.displayMapper(item).toLowerCase();
        final subtitle = widget.subtitleMapper?.call(item)?.toLowerCase() ?? '';

        // Handle both Map and Object for 'codigo' if it exists
        String code = '';
        if (item is Map) {
          code = item['codigo']?.toString().toLowerCase() ?? '';
        }

        return text.contains(query.toLowerCase()) ||
            subtitle.contains(query.toLowerCase()) ||
            code.contains(query.toLowerCase());
      }).toList();
    });
  }

  String get _cleanEntityName {
    final trimmed = widget.title.trim();
    if (trimmed.toLowerCase().startsWith('seleccionar ')) {
      return trimmed.substring('seleccionar '.length).trim();
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final entityName = _cleanEntityName;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      elevation: 8,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Seleccionar $entityName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _filter,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Buscar...',
                  hintStyle: const TextStyle(fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: AppTheme.primaryColor,
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _filteredItems.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 48,
                              color: Colors.grey[300],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No se encontraron resultados',
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 13.5,
                              ),
                            ),
                            if (widget.onAdd != null) ...[
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: widget.onAdd,
                                icon: const Icon(Icons.add, size: 18),
                                label: Text('Agregar nuevo $entityName'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryColor,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 38),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: ListView.separated(
                              itemCount: _filteredItems.length,
                              separatorBuilder: (context, index) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = _filteredItems[index];
                                final title = widget.displayMapper(item);
                                final subtitle = widget.subtitleMapper?.call(
                                  item,
                                );

                                return ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  title: Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: subtitle != null
                                      ? Text(
                                          subtitle,
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                            fontSize: 11.5,
                                          ),
                                        )
                                      : null,
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    size: 18,
                                    color: Colors.grey,
                                  ),
                                  onTap: () => Navigator.pop(
                                    context,
                                    item is Proveedor ? item.id : item['id'],
                                  ),
                                  hoverColor: AppTheme.primaryColor.withValues(
                                    alpha: 0.05,
                                  ),
                                );
                              },
                            ),
                          ),
                          if (widget.onAdd != null) ...[
                            const Divider(height: 12),
                            TextButton.icon(
                              onPressed: widget.onAdd,
                              icon: const Icon(Icons.add_circle, size: 18),
                              label: Text('Crear nuevo $entityName'),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
