import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/app_theme.dart';
import '../../models/compra.dart';
import '../../services/purchase_service.dart';
import '../../widgets/app_alert.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_empty_state.dart';
import '../../widgets/app_header_bar.dart';
import '../../widgets/app_text_field.dart';

/// Pantalla / vista embebible de Recepción de Materiales en Obra.
/// Permite dar entrada a las compras pendientes directamente al inventario del proyecto.
class ReceptionScreen extends StatefulWidget {
  final int? proyectoId;
  final String? proyectoNombre;
  final bool embedded;
  final String searchQuery;
  final VoidCallback? onReceptionCompleted;

  const ReceptionScreen({
    super.key,
    this.proyectoId,
    this.proyectoNombre,
    this.embedded = false,
    this.searchQuery = '',
    this.onReceptionCompleted,
  });

  @override
  State<ReceptionScreen> createState() => _ReceptionScreenState();
}

class _ReceptionScreenState extends State<ReceptionScreen> {
  final PurchaseService _purchaseService = PurchaseService();
  final NumberFormat _currencyFmt = NumberFormat.currency(
    symbol: 'RD\$ ',
    decimalDigits: 2,
  );

  List<Compra> _comprasPendientes = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant ReceptionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.proyectoId != widget.proyectoId) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await _purchaseService.getComprasPendientes();
      final filteredByProject = widget.proyectoId == null
          ? data
          : data.where((c) {
              final pid = c.proyecto?.id ?? c.proyectoId;
              return pid == widget.proyectoId;
            }).toList();

      if (mounted) {
        setState(() {
          _comprasPendientes = filteredByProject;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Error al cargar recepciones pendientes: $e';
        });
      }
    }
  }

  List<Compra> get _visibleCompras {
    final q = widget.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _comprasPendientes;

    return _comprasPendientes.where((c) {
      final prov = (c.proveedor?.name ?? '').toLowerCase();
      final proj = (c.proyecto?.nombre ?? '').toLowerCase();
      final idStr = '#${c.id}';
      final ncf = (c.comprobante ?? '').toLowerCase();
      final hasMaterialMatch = (c.detalles ?? []).any((d) {
        final matName = (d['material']?['nombre'] ?? '').toString().toLowerCase();
        return matName.contains(q);
      });
      return prov.contains(q) ||
          proj.contains(q) ||
          idStr.contains(q) ||
          ncf.contains(q) ||
          hasMaterialMatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody();

    if (widget.embedded) {
      return body;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppHeaderBar(
        title: widget.proyectoNombre != null
            ? 'Recepción: ${widget.proyectoNombre}'
            : 'Recepción de Materiales',
        subtitle: 'Ingreso de compras al inventario de obra',
        badgeLetter: 'R',
        showMenuButton: false,
        onBack: () => Navigator.of(context).pop(),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(
              Icons.refresh_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: _isLoading ? null : _loadData,
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: AppTheme.accentColor,
        ),
      );
    }

    if (_error != null) {
      return AppEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'No se pudo cargar',
        description: _error,
        actionText: 'Reintentar',
        onAction: _loadData,
      );
    }

    final compras = _visibleCompras;
    if (compras.isEmpty) {
      return RefreshIndicator(
        color: AppTheme.accentColor,
        onRefresh: _loadData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.move_to_inbox_rounded,
              title: 'Sin recepciones pendientes',
              description: widget.proyectoId != null
                  ? 'Todas las compras de este proyecto ya fueron recibidas en inventario.'
                  : 'No hay compras pendientes de dar entrada al inventario de obra.',
              actionText: 'Actualizar',
              onAction: _loadData,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppTheme.accentColor,
      onRefresh: _loadData,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double horizontalPad = constraints.maxWidth < 600 ? 14 : 20;
          double cardWidth;
          if (constraints.maxWidth > 1150) {
            cardWidth = (constraints.maxWidth - (horizontalPad * 2) - 24) / 3 - 0.5;
          } else if (constraints.maxWidth > 760) {
            cardWidth = (constraints.maxWidth - (horizontalPad * 2) - 12) / 2 - 0.5;
          } else {
            cardWidth = constraints.maxWidth - (horizontalPad * 2);
          }

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(horizontalPad, 14, horizontalPad, 24),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: compras
                  .map((c) => SizedBox(width: cardWidth, child: _buildCard(c)))
                  .toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCard(Compra c) {
    final detalles = c.detalles ?? [];
    final pendingItemsCount = detalles.where((d) {
      final total = double.tryParse(d['cantidad'].toString()) ?? 0;
      final recibido = double.tryParse((d['cantidad_recibida'] ?? 0).toString()) ?? 0;
      return recibido < total;
    }).length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Encabezado: Factura + Fecha
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'FACTURA #${c.id}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$pendingItemsCount pendiente${pendingItemsCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                c.fecha,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Proveedor y Proyecto destino
          Text(
            c.proveedor?.name ?? 'Proveedor Desconocido',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              const Icon(
                Icons.apartment_rounded,
                size: 14,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  c.proyecto?.nombre ?? 'Proyecto Desconocido',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF2563EB),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          const Divider(height: 18, color: Color(0xFFE2E8F0)),

          // Lista de materiales pendientes
          const Text(
            'Materiales a recibir:',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          ...detalles.map((d) {
            final double total = double.tryParse(d['cantidad'].toString()) ?? 0;
            final double recibido =
                double.tryParse((d['cantidad_recibida'] ?? 0).toString()) ?? 0;
            final bool completo = recibido >= total;
            final String matNombre =
                (d['material']?['nombre'] ?? 'Material').toString();
            final String matUnidad =
                (d['material']?['unidad'] ?? 'UND').toString();

            return Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      completo
                          ? Icons.check_circle_rounded
                          : Icons.pending_rounded,
                      size: 14,
                      color: completo
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF334155),
                          height: 1.25,
                        ),
                        children: [
                          TextSpan(
                            text: '$matNombre ',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: '($recibido / $total $matUnidad)',
                            style: TextStyle(
                              color: completo
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFB45309),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),

          // Pie: Total y botón Recibir
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Compra',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    Text(
                      _currencyFmt.format(c.total),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                AppButton(
                  text: 'Dar Entrada',
                  icon: Icons.move_to_inbox_rounded,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  borderRadius: 8,
                  onPressed: () => _confirmarRecepcion(c),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _confirmarRecepcion(Compra compra) {
    final personController = TextEditingController();
    final Map<int, TextEditingController> itemControllers = {};

    for (final d in compra.detalles ?? []) {
      final double total = double.tryParse(d['cantidad'].toString()) ?? 0;
      final double recibido =
          double.tryParse((d['cantidad_recibida'] ?? 0).toString()) ?? 0;
      final double pendiente = total - recibido;
      if (pendiente > 0 && d['id'] is int) {
        itemControllers[d['id'] as int] = TextEditingController(
          text: pendiente == pendiente.roundToDouble()
              ? pendiente.toInt().toString()
              : pendiente.toStringAsFixed(2),
        );
      }
    }

    if (itemControllers.isEmpty) {
      AppAlert.showToast(
        context,
        'Todos los materiales de esta compra ya fueron recibidos.',
        type: AppAlertType.info,
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        final formKey = GlobalKey<FormState>();
        bool isSubmitting = false;

        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Form(
                    key: formKey,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.move_to_inbox_rounded,
                                  color: AppTheme.accentColor,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Recibir Materiales · Factura #${compra.id}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      compra.proyecto?.nombre ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: isSubmitting
                                    ? null
                                    : () => Navigator.pop(dialogCtx),
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          AppTextField(
                            controller: personController,
                            labelText: '¿Quién recibe en obra? *',
                            hintText: 'Ej. Ing. Juan Pérez',
                            prefixIconData: Icons.person_outline_rounded,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'El nombre es obligatorio';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Cantidades a dar entrada:',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Divider(height: 14, color: Color(0xFFE2E8F0)),
                          ...itemControllers.entries.map((entry) {
                            final d = (compra.detalles ?? []).firstWhere(
                              (element) => element['id'] == entry.key,
                            );
                            final double total =
                                double.tryParse(d['cantidad'].toString()) ?? 0;
                            final double yaRecibido = double.tryParse(
                                  (d['cantidad_recibida'] ?? 0).toString(),
                                ) ??
                                0;
                            final double pendiente = total - yaRecibido;
                            final String unidad =
                                (d['material']?['unidad'] ?? 'UND').toString();

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (d['material']?['nombre'] ?? '')
                                              .toString(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF59E0B)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            'Pendiente: $pendiente $unidad',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Color(0xFFB45309),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 105,
                                    child: AppTextField(
                                      controller: entry.value,
                                      hintText: '0.00',
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d+\.?\d{0,2}'),
                                        ),
                                      ],
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return 'Req.';
                                        }
                                        final qty = double.tryParse(value);
                                        if (qty == null) return 'Inválido';
                                        if (qty < 0) return 'Min 0';
                                        if (qty > pendiente + 0.001) {
                                          return 'Máx $pendiente';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: AppButton(
                                  text: 'Cancelar',
                                  variant: AppButtonVariant.outlined,
                                  size: AppButtonSize.compact,
                                  isFullWidth: true,
                                  onPressed: isSubmitting
                                      ? null
                                      : () => Navigator.pop(dialogCtx),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppButton(
                                  text: 'Dar Entrada',
                                  icon: Icons.check_rounded,
                                  variant: AppButtonVariant.success,
                                  size: AppButtonSize.compact,
                                  isFullWidth: true,
                                  isLoading: isSubmitting,
                                  onPressed: () async {
                                    if (!formKey.currentState!.validate()) {
                                      return;
                                    }

                                    final List<Map<String, dynamic>> items = [];
                                    itemControllers.forEach((id, ctrl) {
                                      final qty =
                                          double.tryParse(ctrl.text) ?? 0;
                                      if (qty > 0) {
                                        items.add({
                                          'compra_detalle_id': id,
                                          'cantidad': qty,
                                        });
                                      }
                                    });

                                    if (items.isEmpty) {
                                      AppAlert.showToast(
                                        context,
                                        'Debe recibir al menos una cantidad mayor a 0.',
                                        type: AppAlertType.warning,
                                      );
                                      return;
                                    }

                                    setDlgState(() => isSubmitting = true);
                                    try {
                                      await _purchaseService.registrarRecepcion(
                                        {
                                          'compra_id': compra.id,
                                          'fecha': DateFormat(
                                            'yyyy-MM-dd',
                                          ).format(DateTime.now()),
                                          'recibido_por':
                                              personController.text.trim(),
                                          'items': items,
                                        },
                                      );
                                      if (dialogCtx.mounted) {
                                        Navigator.pop(dialogCtx);
                                      }
                                      if (mounted) {
                                        await _loadData();
                                        widget.onReceptionCompleted?.call();
                                        if (mounted) {
                                          AppAlert.showToast(
                                            context,
                                            'Inventario de obra actualizado correctamente.',
                                            type: AppAlertType.success,
                                          );
                                        }
                                      }
                                    } catch (e) {
                                      setDlgState(() => isSubmitting = false);
                                      if (mounted) {
                                        AppAlert.showToast(
                                          context,
                                          'Error: $e',
                                          type: AppAlertType.error,
                                        );
                                      }
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
