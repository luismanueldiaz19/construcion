import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../models/proveedor.dart';
import '../services/purchase_service.dart';
import 'app_button.dart';
import 'app_empty_state.dart';
import 'app_status_badge.dart';
import 'app_text_field.dart';
import 'proveedor_dialog.dart';

/// Selector compacto de proveedor con bottom sheet de búsqueda y creación rápida.
///
/// Sigue exactamente el mismo diseño y experiencia que `ClientSelector`.
class ProveedorSelector extends StatelessWidget {
  final Proveedor? selectedProveedor;
  final List<Proveedor>? initialProveedores;
  final ValueChanged<Proveedor?> onChanged;
  final VoidCallback? onProveedorCreated;
  final String labelText;

  const ProveedorSelector({
    super.key,
    this.selectedProveedor,
    this.initialProveedores,
    required this.onChanged,
    this.onProveedorCreated,
    this.labelText = 'Proveedor',
  });

  void _showProveedorSearchModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProveedorSearchModal(
        initialProveedores: initialProveedores,
        onSelected: (proveedor) {
          onChanged(proveedor);
          Navigator.pop(ctx);
        },
        onProveedorCreated: onProveedorCreated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasProveedor = selectedProveedor != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          labelText,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 5),
        InkWell(
          onTap: () => _showProveedorSearchModal(context),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: hasProveedor ? AppTheme.accentColor : Colors.grey.shade300,
                width: hasProveedor ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.storefront_outlined,
                  size: 18,
                  color: hasProveedor
                      ? AppTheme.accentColor
                      : Colors.grey.shade600,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    selectedProveedor?.name ?? 'Seleccionar proveedor...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          hasProveedor ? FontWeight.w600 : FontWeight.normal,
                      color: hasProveedor
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                    ),
                  ),
                ),
                if (hasProveedor)
                  InkWell(
                    onTap: () => onChanged(null),
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: Colors.grey,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: Colors.grey.shade600,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProveedorSearchModal extends StatefulWidget {
  final List<Proveedor>? initialProveedores;
  final ValueChanged<Proveedor> onSelected;
  final VoidCallback? onProveedorCreated;

  const _ProveedorSearchModal({
    this.initialProveedores,
    required this.onSelected,
    this.onProveedorCreated,
  });

  @override
  State<_ProveedorSearchModal> createState() => _ProveedorSearchModalState();
}

class _ProveedorSearchModalState extends State<_ProveedorSearchModal> {
  final PurchaseService _purchaseService = PurchaseService();
  final TextEditingController _searchController = TextEditingController();

  List<Proveedor> _allProveedores = [];
  List<Proveedor> _filteredProveedores = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialProveedores != null &&
        widget.initialProveedores!.isNotEmpty) {
      _allProveedores = List<Proveedor>.from(widget.initialProveedores!);
      _filteredProveedores = List<Proveedor>.from(_allProveedores);
    } else {
      _loadProveedores();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProveedores() async {
    setState(() => _isLoading = true);
    try {
      final list = await _purchaseService.getProveedores();
      if (mounted) {
        setState(() {
          _allProveedores = list;
          _applyFilter(_searchController.text);
        });
      }
    } catch (_) {
      // Silencio intencional en carga incremental
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilter(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) {
      _filteredProveedores = List<Proveedor>.from(_allProveedores);
      return;
    }

    _filteredProveedores = _allProveedores.where((p) {
      final name = p.name.toLowerCase();
      final commercial = (p.commercialName ?? '').toLowerCase();
      final rnc = (p.rnc ?? '').toLowerCase();
      final code = (p.code ?? '').toLowerCase();
      final phone = (p.phone ?? '').toLowerCase();
      final mobile = (p.mobile ?? '').toLowerCase();
      return name.contains(q) ||
          commercial.contains(q) ||
          rnc.contains(q) ||
          code.contains(q) ||
          phone.contains(q) ||
          mobile.contains(q);
    }).toList();
  }

  Future<void> _openCreateProveedor() async {
    FocusScope.of(context).unfocus();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProveedorDialog(
        onSaved: () {
          widget.onProveedorCreated?.call();
          _loadProveedores();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.72,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Seleccionar Proveedor',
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
                      onPressed: _openCreateProveedor,
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: AppTextField(
                  controller: _searchController,
                  hintText: 'Buscar por nombre, RNC o teléfono...',
                  prefixIconData: Icons.search_rounded,
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _applyFilter(''));
                          },
                        )
                      : null,
                  onChanged: (val) => setState(() => _applyFilter(val)),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppTheme.accentColor,
                        ),
                      )
                    : _filteredProveedores.isEmpty
                        ? AppEmptyState(
                            icon: Icons.store_mall_directory_outlined,
                            title: 'No se encontraron proveedores',
                            description:
                                'Intenta con otro término o crea un nuevo proveedor.',
                            actionText: 'Nuevo Proveedor',
                            onAction: _openCreateProveedor,
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            itemCount: _filteredProveedores.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final proveedor = _filteredProveedores[index];
                              final rncText =
                                  (proveedor.rnc != null &&
                                          proveedor.rnc!.trim().isNotEmpty)
                                      ? 'RNC: ${proveedor.rnc}'
                                      : 'Sin RNC';
                              final phoneText =
                                  (proveedor.phone != null &&
                                          proveedor.phone!.trim().isNotEmpty)
                                      ? ' · ${proveedor.phone}'
                                      : '';

                              return ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                leading: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: AppTheme.primaryColor
                                      .withValues(alpha: 0.08),
                                  child: const Icon(
                                    Icons.storefront_outlined,
                                    size: 16,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                title: Text(
                                  proveedor.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  '$rncText$phoneText',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                trailing: AppStatusBadge(
                                  label: proveedor.classification,
                                  type: AppStatusType.neutral,
                                ),
                                onTap: () => widget.onSelected(proveedor),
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
