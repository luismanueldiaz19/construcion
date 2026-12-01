import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import '../services/inventory_service.dart';
import 'app_alert.dart';
import 'app_button.dart';
import 'app_empty_state.dart';
import 'app_text_field.dart';

/// Bottom sheet moderno y compacto para buscar, filtrar y crear productos/materiales.
///
/// Sigue el mismo lenguaje visual que `ClientSelector` y `ProveedorSelector`.
class MaterialSelectorSheet extends StatefulWidget {
  final List<dynamic> materiales;
  final Set<int> alreadySelectedIds;
  final Future<List<dynamic>> Function(Map<String, dynamic> data)?
      onCreateMaterial;

  const MaterialSelectorSheet({
    super.key,
    required this.materiales,
    this.alreadySelectedIds = const {},
    this.onCreateMaterial,
  });

  static Future<int?> show(
    BuildContext context, {
    required List<dynamic> materiales,
    Set<int> alreadySelectedIds = const {},
    Future<List<dynamic>> Function(Map<String, dynamic> data)? onCreateMaterial,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MaterialSelectorSheet(
        materiales: materiales,
        alreadySelectedIds: alreadySelectedIds,
        onCreateMaterial: onCreateMaterial,
      ),
    );
  }

  @override
  State<MaterialSelectorSheet> createState() => _MaterialSelectorSheetState();
}

class _MaterialSelectorSheetState extends State<MaterialSelectorSheet> {
  final TextEditingController _searchController = TextEditingController();
  final NumberFormat _currencyFmt = NumberFormat.currency(
    symbol: 'RD\$ ',
    decimalDigits: 2,
  );

  late List<dynamic> _allMateriales;
  late List<dynamic> _filteredMateriales;
  String? _selectedCategoria;

  @override
  void initState() {
    super.initState();
    _allMateriales = List<dynamic>.from(widget.materiales);
    _filteredMateriales = List<dynamic>.from(_allMateriales);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _categoriaNombre(dynamic m) {
    if (m is Map) {
      final cat = m['categoria'];
      if (cat is Map && cat['nombre'] != null) {
        return cat['nombre'].toString().trim();
      }
      if (m['categoria_nombre'] != null) {
        return m['categoria_nombre'].toString().trim();
      }
    }
    return '';
  }

  List<String> get _categoriasDisponibles {
    final set = <String>{};
    for (final m in _allMateriales) {
      final cat = _categoriaNombre(m);
      if (cat.isNotEmpty) set.add(cat);
    }
    final list = set.toList()..sort();
    return list;
  }

  void _applyFilters() {
    final q = _searchController.text.trim().toLowerCase();
    _filteredMateriales = _allMateriales.where((m) {
      if (m is! Map) return false;
      final nombre = (m['nombre'] ?? '').toString().toLowerCase();
      final codigo = (m['codigo'] ?? '').toString().toLowerCase();
      final unidad = (m['unidad'] ?? '').toString().toLowerCase();
      final cat = _categoriaNombre(m);

      final matchesCat =
          _selectedCategoria == null || cat == _selectedCategoria;
      final matchesQuery = q.isEmpty ||
          nombre.contains(q) ||
          codigo.contains(q) ||
          unidad.contains(q) ||
          cat.toLowerCase().contains(q);

      return matchesCat && matchesQuery;
    }).toList();
  }

  Future<void> _openQuickCreateDialog() async {
    FocusScope.of(context).unfocus();
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _QuickCreateMaterialDialog(),
    );

    if (created == null || !mounted) return;

    try {
      List<dynamic> updated;
      if (widget.onCreateMaterial != null) {
        updated = await widget.onCreateMaterial!(created);
      } else {
        final service = InventoryService();
        await service.createMaterial(created);
        updated = await service.getMateriales();
      }

      if (!mounted) return;
      setState(() {
        _allMateriales = List<dynamic>.from(updated);
        _applyFilters();
      });

      // Seleccionar automáticamente el producto recién creado si lo encontramos por código
      final newCode = created['codigo']?.toString().trim();
      final match = _allMateriales.cast<dynamic>().firstWhere(
        (m) => m is Map && m['codigo']?.toString().trim() == newCode,
        orElse: () => null,
      );
      if (match is Map && match['id'] is int && mounted) {
        Navigator.pop(context, match['id'] as int);
      }
    } catch (e) {
      if (mounted) {
        AppAlert.showToast(
          context,
          'Error al crear producto: $e',
          type: AppAlertType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final categorias = _categoriasDisponibles;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.76,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Encabezado
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Seleccionar Producto',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    AppButton(
                      text: 'Crear',
                      icon: Icons.add_rounded,
                      size: AppButtonSize.compact,
                      variant: AppButtonVariant.outlined,
                      borderRadius: 8,
                      onPressed: _openQuickCreateDialog,
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Buscador
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: AppTextField(
                  controller: _searchController,
                  hintText: 'Buscar por nombre, código o unidad...',
                  prefixIconData: Icons.search_rounded,
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () {
                            _searchController.clear();
                            setState(_applyFilters);
                          },
                        )
                      : null,
                  onChanged: (_) => setState(_applyFilters),
                ),
              ),
              // Filtros rápidos por categoría
              if (categorias.isNotEmpty)
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _CategoryPill(
                        label: 'Todos',
                        selected: _selectedCategoria == null,
                        onTap: () => setState(() {
                          _selectedCategoria = null;
                          _applyFilters();
                        }),
                      ),
                      ...categorias.map(
                        (cat) => _CategoryPill(
                          label: cat,
                          selected: _selectedCategoria == cat,
                          onTap: () => setState(() {
                            _selectedCategoria = cat;
                            _applyFilters();
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              // Listado compacto de productos
              Expanded(
                child: _filteredMateriales.isEmpty
                    ? AppEmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No se encontraron productos',
                        description:
                            'Intenta con otro término o crea un nuevo material.',
                        actionText: 'Nuevo Producto',
                        onAction: _openQuickCreateDialog,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        itemCount: _filteredMateriales.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        itemBuilder: (context, index) {
                          final m = _filteredMateriales[index] as Map;
                          final int? id = m['id'] is int
                              ? m['id'] as int
                              : int.tryParse(m['id']?.toString() ?? '');
                          final bool isAdded =
                              id != null && widget.alreadySelectedIds.contains(id);
                          final String codigo =
                              (m['codigo'] ?? 'S/C').toString().trim();
                          final String nombre =
                              (m['nombre'] ?? '').toString().trim();
                          final String unidad =
                              (m['unidad'] ?? 'UND').toString().trim();
                          final String cat = _categoriaNombre(m);
                          final double precio = double.tryParse(
                                m['precio_costo']?.toString() ?? '0',
                              ) ??
                              0.0;

                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: (id == null || isAdded)
                                ? null
                                : () => Navigator.pop(context, id),
                            child: Opacity(
                              opacity: isAdded ? 0.55 : 1.0,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: (isAdded
                                                ? const Color(0xFF16A34A)
                                                : AppTheme.primaryColor)
                                            .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        isAdded
                                            ? Icons.check_rounded
                                            : Icons.inventory_2_outlined,
                                        size: 16,
                                        color: isAdded
                                            ? const Color(0xFF16A34A)
                                            : AppTheme.primaryColor,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 5,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF0F172A)
                                                      .withValues(alpha: 0.06),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  codigo,
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    fontFamily: 'monospace',
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                              if (cat.isNotEmpty) ...[
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                              0xFF2563EB)
                                                          .withValues(
                                                              alpha: 0.08),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    child: Text(
                                                      cat,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color:
                                                            Color(0xFF2563EB),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            nombre,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.textPrimary,
                                              height: 1.2,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            isAdded
                                                ? 'Ya agregado · $unidad'
                                                : 'Unidad: $unidad',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: isAdded
                                                  ? const Color(0xFF16A34A)
                                                  : AppTheme.textSecondary,
                                              fontWeight: isAdded
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          _currencyFmt.format(precio),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Ref. costo',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            color: Colors.grey.shade500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.accentColor : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.accentColor : const Color(0xFFE2E8F0),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickCreateMaterialDialog extends StatefulWidget {
  const _QuickCreateMaterialDialog();

  @override
  State<_QuickCreateMaterialDialog> createState() =>
      _QuickCreateMaterialDialogState();
}

class _QuickCreateMaterialDialogState
    extends State<_QuickCreateMaterialDialog> {
  final _codigoCtrl = TextEditingController(
    text:
        'MAT-${(DateTime.now().millisecondsSinceEpoch % 100000).toString().padLeft(5, '0')}',
  );
  final _nombreCtrl = TextEditingController();
  final _unidadCtrl = TextEditingController(text: 'UND');
  final _precioCtrl = TextEditingController(text: '0');

  @override
  void dispose() {
    _codigoCtrl.dispose();
    _nombreCtrl.dispose();
    _unidadCtrl.dispose();
    _precioCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_nombreCtrl.text.trim().isEmpty) {
      AppAlert.showToast(
        context,
        'El nombre del producto es obligatorio.',
        type: AppAlertType.warning,
      );
      return;
    }

    Navigator.pop<Map<String, dynamic>>(context, {
      'codigo': _codigoCtrl.text.trim().toUpperCase(),
      'nombre': _nombreCtrl.text.trim().toUpperCase(),
      'descripcion': '',
      'unidad': _unidadCtrl.text.trim().isEmpty
          ? 'UND'
          : _unidadCtrl.text.trim().toUpperCase(),
      'precio_costo': double.tryParse(_precioCtrl.text.trim()) ?? 0.0,
      'stock_global': 0,
      'estado': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.add_box_outlined,
                      size: 20,
                      color: AppTheme.accentColor,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Nuevo Producto',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _nombreCtrl,
                  labelText: 'Nombre del Producto *',
                  hintText: 'Ej: CEMENTO GRIS DOMICEM',
                  prefixIconData: Icons.inventory_2_outlined,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _codigoCtrl,
                        labelText: 'Código',
                        hintText: 'MAT-001',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        controller: _unidadCtrl,
                        labelText: 'Unidad',
                        hintText: 'UND, FUNDA, M3...',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AppTextField(
                  controller: _precioCtrl,
                  labelText: 'Costo de Referencia (RD\$)',
                  hintText: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  prefixIconData: Icons.attach_money_rounded,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Cancelar',
                        variant: AppButtonVariant.outlined,
                        size: AppButtonSize.compact,
                        isFullWidth: true,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        text: 'Guardar',
                        icon: Icons.check_rounded,
                        variant: AppButtonVariant.primary,
                        size: AppButtonSize.compact,
                        isFullWidth: true,
                        onPressed: _submit,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
