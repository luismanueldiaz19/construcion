import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/app_theme.dart';
import '../../../../widgets/app_alert.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_empty_state.dart';
import '../../../../widgets/material_selector_sheet.dart';
import '../providers/purchase_provider.dart';

/// Tarjeta compacta tipo "Carrito de Compras" para la vista móvil de Nueva Orden de Compra.
/// Muestra el resumen de artículos y abre el sheet interactivo del carrito sin generar
/// listas infinitas ni scroll largo en el formulario principal.
class PurchaseCartSummaryCard extends StatelessWidget {
  const PurchaseCartSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PurchaseProvider>();
    final validItems = provider.filledItems;
    final count = validItems.length;
    final total = provider.totalAmount;
    final fmt = NumberFormat.currency(symbol: 'RD\$ ', decimalDigits: 2);

    // Vista previa resumida de los primeros 2 artículos
    String previewText;
    if (count == 0) {
      previewText = 'Aún no has agregado materiales a esta compra';
    } else {
      final names = validItems.take(2).map((item) {
        final mat = provider.findMaterialById(item['material_id'] as int?);
        final name = (mat?['nombre'] ?? 'Producto').toString();
        final qty = (item['cantidad'] as num?)?.toDouble() ?? 0;
        final qtyLabel =
            qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();
        return '$name (×$qtyLabel)';
      }).join(' · ');
      previewText = count > 2 ? '$names · +${count - 2} más' : names;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: count > 0
              ? AppTheme.accentColor.withValues(alpha: 0.35)
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => PurchaseCartSheet.show(context, provider),
            child: Row(
              children: [
                // Icono de carrito con badge numérico
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: count > 0
                            ? AppTheme.accentColor.withValues(alpha: 0.1)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.shopping_cart_rounded,
                        size: 20,
                        color: count > 0
                            ? AppTheme.accentColor
                            : const Color(0xFF64748B),
                      ),
                    ),
                    if (count > 0)
                      Positioned(
                        top: -5,
                        right: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accentColor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Carrito de Artículos',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            fmt.format(total),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: count > 0
                                  ? AppTheme.accentColor
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        previewText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Agregar',
                  icon: Icons.add_rounded,
                  variant: AppButtonVariant.outlined,
                  size: AppButtonSize.compact,
                  isFullWidth: true,
                  borderRadius: 8,
                  onPressed: () => openPurchaseMaterialPicker(context, provider),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  text: count > 0 ? 'Ver Carrito ($count)' : 'Ver Carrito',
                  icon: Icons.shopping_cart_checkout_rounded,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  isFullWidth: true,
                  borderRadius: 8,
                  onPressed: () => PurchaseCartSheet.show(context, provider),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Abre el selector moderno de productos y agrega directamente al carrito.
Future<void> openPurchaseMaterialPicker(
  BuildContext context,
  PurchaseProvider provider,
) async {
  final alreadySelectedIds = provider.items
      .map((item) => item['material_id'])
      .whereType<int>()
      .toSet();

  final selectedId = await MaterialSelectorSheet.show(
    context,
    materiales: provider.materiales,
    alreadySelectedIds: alreadySelectedIds,
    onCreateMaterial: (data) async {
      await provider.quickAddMaterial(data);
      return provider.materiales;
    },
  );

  if (selectedId == null || !context.mounted) return;

  try {
    provider.addMaterialToCart(selectedId);
    AppAlert.showToast(
      context,
      'Producto agregado al carrito.',
      type: AppAlertType.success,
      duration: const Duration(milliseconds: 1400),
    );
  } catch (e) {
    AppAlert.showToast(
      context,
      e.toString().replaceAll('Exception: ', ''),
      type: AppAlertType.warning,
    );
  }
}

/// Bottom sheet interactivo del Carrito de Compra: permite ver todos los artículos,
/// ajustar cantidades con botones `-/+` o escritura directa, modificar precios y eliminar.
class PurchaseCartSheet extends StatelessWidget {
  const PurchaseCartSheet({super.key});

  static Future<void> show(BuildContext context, PurchaseProvider provider) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChangeNotifierProvider<PurchaseProvider>.value(
        value: provider,
        child: const PurchaseCartSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PurchaseProvider>();
    final fmt = NumberFormat.currency(symbol: 'RD\$ ', decimalDigits: 2);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    // Lista de entradas (índice real en provider.items + mapa del ítem) solo con material seleccionado
    final validEntries = provider.items
        .asMap()
        .entries
        .where((e) => e.value['material_id'] != null)
        .toList();

    final total = provider.totalAmount;
    final subtotal = total / 1.18;
    final itbis = total - subtotal;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.82,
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
              // Cabecera del Carrito
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppTheme.accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.shopping_cart_rounded,
                        size: 18,
                        color: AppTheme.accentColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Carrito de Compra',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            '${validEntries.length} artículo${validEntries.length == 1 ? '' : 's'} · Toca para editar cantidad o precio',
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
                    AppButton(
                      text: 'Agregar',
                      icon: Icons.add_rounded,
                      size: AppButtonSize.compact,
                      variant: AppButtonVariant.outlined,
                      borderRadius: 8,
                      onPressed: () =>
                          openPurchaseMaterialPicker(context, provider),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              // Lista de ítems del carrito
              Expanded(
                child: validEntries.isEmpty
                    ? AppEmptyState(
                        icon: Icons.shopping_cart_outlined,
                        title: 'Tu carrito está vacío',
                        description:
                            'Agrega los materiales y suministros para esta orden de compra.',
                        actionText: 'Agregar Producto',
                        onAction: () =>
                            openPurchaseMaterialPicker(context, provider),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                        itemCount: validEntries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final entry = validEntries[idx];
                          final realIndex = entry.key;
                          final item = entry.value;
                          final matId = item['material_id'] as int;
                          final material = provider.findMaterialById(matId);

                          return _CartItemTile(
                            key: ValueKey('cart_item_$matId'),
                            realIndex: realIndex,
                            item: item,
                            material: material,
                            formatter: fmt,
                            onCantidadChanged: (v) =>
                                provider.updateItemCantidad(realIndex, v),
                            onPrecioChanged: (v) =>
                                provider.updateItemPrecio(realIndex, v),
                            onRemove: () => provider.removeItem(realIndex),
                          );
                        },
                      ),
              ),

              // Pie fijo del Carrito con totales y confirmación
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  14 + MediaQuery.of(context).padding.bottom,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(
                    top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _MiniTotal(
                          label: 'SUB-TOTAL',
                          value: fmt.format(subtotal),
                        ),
                        _MiniTotal(
                          label: 'ITBIS (18%)',
                          value: fmt.format(itbis),
                        ),
                        _MiniTotal(
                          label: 'TOTAL',
                          value: fmt.format(total),
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      text: 'Listo · Continuar con la Orden',
                      icon: Icons.check_rounded,
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.compact,
                      isFullWidth: true,
                      borderRadius: 10,
                      onPressed: () => Navigator.pop(context),
                    ),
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

class _CartItemTile extends StatefulWidget {
  final int realIndex;
  final Map<String, dynamic> item;
  final Map<dynamic, dynamic>? material;
  final NumberFormat formatter;
  final ValueChanged<double> onCantidadChanged;
  final ValueChanged<double> onPrecioChanged;
  final VoidCallback onRemove;

  const _CartItemTile({
    super.key,
    required this.realIndex,
    required this.item,
    required this.material,
    required this.formatter,
    required this.onCantidadChanged,
    required this.onPrecioChanged,
    required this.onRemove,
  });

  @override
  State<_CartItemTile> createState() => _CartItemTileState();
}

class _CartItemTileState extends State<_CartItemTile> {
  late TextEditingController _qtyController;
  late TextEditingController _priceController;
  final FocusNode _qtyFocus = FocusNode();
  final FocusNode _priceFocus = FocusNode();

  String _formatQty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    final qty = (widget.item['cantidad'] as num?)?.toDouble() ?? 1.0;
    final price = (widget.item['precio_unitario'] as num?)?.toDouble() ?? 0.0;
    _qtyController = TextEditingController(text: _formatQty(qty));
    _priceController = TextEditingController(text: price.toStringAsFixed(2));
  }

  @override
  void didUpdateWidget(covariant _CartItemTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final qty = (widget.item['cantidad'] as num?)?.toDouble() ?? 1.0;
    final price = (widget.item['precio_unitario'] as num?)?.toDouble() ?? 0.0;

    if (!_qtyFocus.hasFocus) {
      final formattedQty = _formatQty(qty);
      if (_qtyController.text != formattedQty) {
        _qtyController.text = formattedQty;
      }
    }
    if (!_priceFocus.hasFocus) {
      final formattedPrice = price.toStringAsFixed(2);
      if (_priceController.text != formattedPrice) {
        _priceController.text = formattedPrice;
      }
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _priceController.dispose();
    _qtyFocus.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  void _stepQuantity(double delta) {
    final current = (widget.item['cantidad'] as num?)?.toDouble() ?? 1.0;
    final next = (current + delta).clamp(0.01, 999999.0);
    final rounded = double.parse(next.toStringAsFixed(2));
    _qtyController.text = _formatQty(rounded);
    widget.onCantidadChanged(rounded);
  }

  @override
  Widget build(BuildContext context) {
    final nombre = (widget.material?['nombre'] ?? 'Material').toString();
    final codigo = (widget.material?['codigo'] ?? 'S/C').toString();
    final unidad = (widget.material?['unidad'] ?? 'UND').toString();
    final qty = (widget.item['cantidad'] as num?)?.toDouble() ?? 0.0;
    final price = (widget.item['precio_unitario'] as num?)?.toDouble() ?? 0.0;
    final lineTotal = qty * price;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Título del producto + botón eliminar
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$codigo · $unidad',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: widget.onRemove,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Controles de Cantidad (stepper + input) + Precio Unitario + Subtotal
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Stepper + campo cantidad
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cantidad',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => _stepQuantity(-1),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(7),
                          ),
                          child: const SizedBox(
                            width: 30,
                            height: 36,
                            child: Icon(
                              Icons.remove_rounded,
                              size: 15,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          child: TextField(
                            controller: _qtyController,
                            focusNode: _qtyFocus,
                            textAlign: TextAlign.center,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 2,
                                vertical: 8,
                              ),
                            ),
                            onChanged: (val) {
                              final parsed = double.tryParse(val) ?? 0.0;
                              widget.onCantidadChanged(parsed);
                            },
                          ),
                        ),
                        InkWell(
                          onTap: () => _stepQuantity(1),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(7),
                          ),
                          child: const SizedBox(
                            width: 30,
                            height: 36,
                            child: Icon(
                              Icons.add_rounded,
                              size: 15,
                              color: AppTheme.accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),

              // Campo Precio Unitario editable
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Precio Unit.',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _priceController,
                        focusNode: _priceFocus,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixText: '\$ ',
                          prefixStyle: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: AppTheme.accentColor,
                              width: 1.3,
                            ),
                          ),
                        ),
                        onChanged: (val) {
                          final parsed = double.tryParse(val) ?? 0.0;
                          widget.onPrecioChanged(parsed);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Total de la línea
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    widget.formatter.format(lineTotal),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniTotal extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _MiniTotal({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          highlight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: highlight ? AppTheme.accentColor : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          style: TextStyle(
            fontSize: highlight ? 14.5 : 12.5,
            fontWeight: FontWeight.w800,
            color: highlight ? AppTheme.accentColor : AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
