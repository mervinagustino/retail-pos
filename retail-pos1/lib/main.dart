import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_shell.dart';
import 'bluetooth_scale_service.dart';
import 'customer_display_service.dart';
import 'native_customer_display_service.dart';
import 'firebase_options.dart';
import 'local_state_store.dart';

String? _firebaseBootError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    _firebaseBootError = '$e';
  }
  runApp(const ZirtechPosApp());
}

class ZirtechPosApp extends StatefulWidget {
  const ZirtechPosApp({super.key});
  @override
  State<ZirtechPosApp> createState() => _ZirtechPosAppState();
}

class _ZirtechPosAppState extends State<ZirtechPosApp> {
  final AppState state = AppState();

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'ZIRTECH POS',
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4CAF50),
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: const Color(0xFFF3F4F6),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4CAF50),
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: const Color(0xFF121417),
          ),
          themeMode: state.darkMode ? ThemeMode.dark : ThemeMode.light,
          home: AppShell(state: state),
        );
      },
    );
  }
}

enum StaffRole { owner, admin, manager, cashier }

class UserAccount {
  final String id;
  final String name;
  final String pin;
  final StaffRole role;
  final List<String> permissions;
  String? storeId;
  bool active;

  UserAccount({
    required this.id,
    required this.name,
    required this.pin,
    required this.role,
    required this.permissions,
    this.storeId,
    this.active = true,
  });

  bool can(String permission) =>
      role == StaffRole.owner ||
      role == StaffRole.admin ||
      permissions.contains(permission);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'pin': pin,
        'role': role.name,
        'permissions': permissions,
        'storeId': storeId,
        'active': active,
      };

  static UserAccount fromJson(Map<String, dynamic> j) {
    final roleName = '${j['role'] ?? 'cashier'}';
    final role = StaffRole.values.firstWhere(
      (r) => r.name == roleName,
      orElse: () => StaffRole.cashier,
    );
    return UserAccount(
      id: '${j['id'] ?? ''}',
      name: '${j['name'] ?? ''}',
      pin: '${j['pin'] ?? '0000'}',
      role: role,
      permissions: ((j['permissions'] as List?) ?? const [])
          .map((e) => '$e')
          .toList(),
      storeId: j['storeId'] == null ? null : '${j['storeId']}',
      active: j['active'] != false,
    );
  }
}

class StoreOwnerAccount {
  final String id;
  String fullName;
  String address;
  String email;
  String username;
  String password;
  String rfidCardNumber;
  String accessRole;
  double storageQuotaMb;
  double storageUsedMb;
  bool active;

  StoreOwnerAccount({
    required this.id,
    required this.fullName,
    this.address = '',
    required this.email,
    required this.username,
    required this.password,
    this.rfidCardNumber = '',
    this.accessRole = 'Store Owner',
    this.storageQuotaMb = 50.0,
    this.storageUsedMb = 0.0,
    this.active = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'address': address,
        'email': email,
        'username': username,
        'password': password,
        'rfidCardNumber': rfidCardNumber,
        'accessRole': accessRole,
        'storageQuotaMb': storageQuotaMb,
        'storageUsedMb': storageUsedMb,
        'active': active,
      };

  static StoreOwnerAccount fromJson(Map<String, dynamic> j) => StoreOwnerAccount(
        id: '${j['id'] ?? ''}',
        fullName: '${j['fullName'] ?? ''}',
        address: '${j['address'] ?? ''}',
        email: '${j['email'] ?? ''}',
        username: '${j['username'] ?? ''}',
        password: '${j['password'] ?? ''}',
        rfidCardNumber: '${j['rfidCardNumber'] ?? ''}',
        accessRole: '${j['accessRole'] ?? 'Store Owner'}',
        storageQuotaMb: (j['storageQuotaMb'] as num?)?.toDouble() ?? 50.0,
        storageUsedMb: (j['storageUsedMb'] as num?)?.toDouble() ?? 0.0,
        active: j['active'] != false,
      );
}

class StoreLocation {
  final String id;
  String name;
  String address;
  String tin;
  String phone;
  String receiptHeader;
  String receiptFooter;
  double storageQuotaMb;
  double storageUsedMb;
  String licenseKey;
  DateTime? licenseExpiresAt;
  String? ownerAccountId;
  bool active;

  StoreLocation({
    required this.id,
    required this.name,
    required this.address,
    this.tin = '000-000-000-000',
    this.phone = '+63 900 000 0000',
    this.receiptHeader = 'Thank you for shopping with us!',
    this.receiptFooter = 'Goods sold are subject to store return policy.',
    this.storageQuotaMb = 50.0,
    this.storageUsedMb = 0.0,
    this.licenseKey = '',
    this.licenseExpiresAt,
    this.ownerAccountId,
    this.active = true,
  });

  bool get licenseExpired =>
      licenseExpiresAt != null && DateTime.now().isAfter(licenseExpiresAt!);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'tin': tin,
        'phone': phone,
        'receiptHeader': receiptHeader,
        'receiptFooter': receiptFooter,
        'storageQuotaMb': storageQuotaMb,
        'storageUsedMb': storageUsedMb,
        'licenseKey': licenseKey,
        'licenseExpiresAt': licenseExpiresAt?.toIso8601String(),
        'ownerAccountId': ownerAccountId,
        'active': active,
      };

  static StoreLocation fromJson(Map<String, dynamic> j) => StoreLocation(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        address: '${j['address'] ?? ''}',
        tin: '${j['tin'] ?? '000-000-000-000'}',
        phone: '${j['phone'] ?? '+63 900 000 0000'}',
        receiptHeader:
            '${j['receiptHeader'] ?? 'Thank you for shopping with us!'}',
        receiptFooter:
            '${j['receiptFooter'] ?? 'Goods sold are subject to store return policy.'}',
        storageQuotaMb: (j['storageQuotaMb'] as num?)?.toDouble() ?? 50.0,
        storageUsedMb: (j['storageUsedMb'] as num?)?.toDouble() ?? 0.0,
        licenseKey: '${j['licenseKey'] ?? ''}',
        licenseExpiresAt: j['licenseExpiresAt'] == null
            ? null
            : DateTime.tryParse('${j['licenseExpiresAt']}'),
        ownerAccountId:
            j['ownerAccountId'] == null ? null : '${j['ownerAccountId']}',
        active: j['active'] != false,
      );
}

class ProductVariant {
  final String id;
  final String name;
  final String sku;
  final String barcode;
  final double price;
  final double cost;
  int stock;

  ProductVariant({
    required this.id,
    required this.name,
    required this.sku,
    required this.barcode,
    required this.price,
    required this.cost,
    required this.stock,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sku': sku,
        'barcode': barcode,
        'price': price,
        'cost': cost,
        'stock': stock,
      };

  static ProductVariant fromJson(Map<String, dynamic> j) => ProductVariant(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        sku: '${j['sku'] ?? ''}',
        barcode: '${j['barcode'] ?? ''}',
        price: (j['price'] as num?)?.toDouble() ?? 0,
        cost: (j['cost'] as num?)?.toDouble() ?? 0,
        stock: (j['stock'] as num?)?.toInt() ?? 0,
      );
}

class ModifierOption {
  final String name;
  final double priceDelta;
  const ModifierOption(this.name, this.priceDelta);

  Map<String, dynamic> toJson() => {'name': name, 'priceDelta': priceDelta};
  static ModifierOption fromJson(Map<String, dynamic> j) => ModifierOption(
        '${j['name'] ?? ''}',
        (j['priceDelta'] as num?)?.toDouble() ?? 0,
      );
}

class ModifierGroup {
  final String name;
  final bool multiSelect;
  final List<ModifierOption> options;
  const ModifierGroup({
    required this.name,
    this.multiSelect = false,
    required this.options,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'multiSelect': multiSelect,
        'options': options.map((o) => o.toJson()).toList(),
      };
  static ModifierGroup fromJson(Map<String, dynamic> j) => ModifierGroup(
        name: '${j['name'] ?? ''}',
        multiSelect: j['multiSelect'] == true,
        options: ((j['options'] as List?) ?? const [])
            .whereType()
            .map((o) => ModifierOption.fromJson(Map<String, dynamic>.from(o)))
            .toList(),
      );
}

class CompositeComponent {
  final String productId;
  final double qtyPerUnit;
  const CompositeComponent({required this.productId, required this.qtyPerUnit});

  Map<String, dynamic> toJson() =>
      {'productId': productId, 'qtyPerUnit': qtyPerUnit};
  static CompositeComponent fromJson(Map<String, dynamic> j) =>
      CompositeComponent(
        productId: '${j['productId'] ?? ''}',
        qtyPerUnit: (j['qtyPerUnit'] as num?)?.toDouble() ?? 1,
      );
}

class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double cost;
  final String sku;
  final String barcode;
  final Color color;
  final IconData icon;
  final String? imagePath;
  final bool soldByWeight;
  final String unitLabel;
  final String kitchenStation;
  int stock;
  int lowStockThreshold;
  bool trackStock;
  bool active;
  final List<ProductVariant> variants;
  final List<ModifierGroup> modifiers;
  final List<CompositeComponent> recipe;
  final String storeId;

  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.cost,
    required this.sku,
    required this.barcode,
    required this.color,
    required this.icon,
    this.imagePath,
    this.soldByWeight = false,
    this.unitLabel = 'pc',
    this.kitchenStation = 'Counter',
    required this.stock,
    this.lowStockThreshold = 8,
    this.trackStock = true,
    this.active = true,
    this.variants = const [],
    this.modifiers = const [],
    this.recipe = const [],
    this.storeId = 'store-1',
  });

  bool get isComposite => recipe.isNotEmpty;
  bool get isLowStock => trackStock && stock <= lowStockThreshold;

  Product copyWith({
    String? name,
    String? category,
    double? price,
    double? cost,
    String? sku,
    String? barcode,
    Color? color,
    IconData? icon,
    String? imagePath,
    bool clearImagePath = false,
    bool? soldByWeight,
    String? unitLabel,
    String? kitchenStation,
    int? stock,
    int? lowStockThreshold,
    bool? trackStock,
    bool? active,
    List<ProductVariant>? variants,
    List<ModifierGroup>? modifiers,
    List<CompositeComponent>? recipe,
    String? storeId,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      cost: cost ?? this.cost,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      soldByWeight: soldByWeight ?? this.soldByWeight,
      unitLabel: unitLabel ?? this.unitLabel,
      kitchenStation: kitchenStation ?? this.kitchenStation,
      stock: stock ?? this.stock,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      trackStock: trackStock ?? this.trackStock,
      active: active ?? this.active,
      variants: variants ?? this.variants,
      modifiers: modifiers ?? this.modifiers,
      recipe: recipe ?? this.recipe,
      storeId: storeId ?? this.storeId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'cost': cost,
        'sku': sku,
        'barcode': barcode,
        'colorValue': color.toARGB32(),
        'iconCodePoint': icon.codePoint,
        'imagePath': imagePath,
        'soldByWeight': soldByWeight,
        'unitLabel': unitLabel,
        'kitchenStation': kitchenStation,
        'stock': stock,
        'lowStockThreshold': lowStockThreshold,
        'trackStock': trackStock,
        'active': active,
        'variants': variants.map((v) => v.toJson()).toList(),
        'modifiers': modifiers.map((m) => m.toJson()).toList(),
        'recipe': recipe.map((r) => r.toJson()).toList(),
        'storeId': storeId,
      };

  static Product fromJson(Map<String, dynamic> j) => Product(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        category: '${j['category'] ?? 'General'}',
        price: (j['price'] as num?)?.toDouble() ?? 0,
        cost: (j['cost'] as num?)?.toDouble() ?? 0,
        sku: '${j['sku'] ?? ''}',
        barcode: '${j['barcode'] ?? ''}',
        color: Color((j['colorValue'] as num?)?.toInt() ?? 0xFF4CAF50),
        icon: IconData(
          (j['iconCodePoint'] as num?)?.toInt() ?? Icons.inventory_2.codePoint,
          fontFamily: 'MaterialIcons',
        ),
        imagePath: j['imagePath'] == null ? null : '${j['imagePath']}',
        soldByWeight: j['soldByWeight'] == true,
        unitLabel: '${j['unitLabel'] ?? 'pc'}',
        kitchenStation: '${j['kitchenStation'] ?? 'Counter'}',
        stock: (j['stock'] as num?)?.toInt() ?? 0,
        lowStockThreshold: (j['lowStockThreshold'] as num?)?.toInt() ?? 8,
        trackStock: j['trackStock'] != false,
        active: j['active'] != false,
        variants: ((j['variants'] as List?) ?? const [])
            .whereType()
            .map((v) => ProductVariant.fromJson(Map<String, dynamic>.from(v)))
            .toList(),
        modifiers: ((j['modifiers'] as List?) ?? const [])
            .whereType()
            .map((m) => ModifierGroup.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        recipe: ((j['recipe'] as List?) ?? const [])
            .whereType()
            .map((r) => CompositeComponent.fromJson(Map<String, dynamic>.from(r)))
            .toList(),
        storeId: '${j['storeId'] ?? 'store-1'}',
      );
}

class CartItem {
  final Product product;
  final ProductVariant? variant;
  final List<ModifierOption> selectedModifiers;
  final double quantity;
  final String note;
  final double itemDiscount;

  CartItem({
    required this.product,
    this.variant,
    this.selectedModifiers = const [],
    required this.quantity,
    this.note = '',
    this.itemDiscount = 0,
  });

  String get lineKey =>
      '${product.id}|${variant?.id ?? 'base'}|${selectedModifiers.map((m) => m.name).join(',')}|$note';

  double get baseUnitPrice => variant?.price ?? product.price;
  double get unitCost => variant?.cost ?? product.cost;
  double get modifierTotal =>
      selectedModifiers.fold(0.0, (s, m) => s + m.priceDelta);
  double get effectiveUnitPrice => baseUnitPrice + modifierTotal;
  double get lineSubtotal =>
      (effectiveUnitPrice * quantity - itemDiscount).clamp(0, double.infinity);
  double get lineCost => unitCost * quantity;

  CartItem copyWith({
    double? quantity,
    String? note,
    double? itemDiscount,
  }) {
    return CartItem(
      product: product,
      variant: variant,
      selectedModifiers: selectedModifiers,
      quantity: quantity ?? this.quantity,
      note: note ?? this.note,
      itemDiscount: itemDiscount ?? this.itemDiscount,
    );
  }

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'variant': variant?.toJson(),
        'selectedModifiers': selectedModifiers.map((m) => m.toJson()).toList(),
        'quantity': quantity,
        'note': note,
        'itemDiscount': itemDiscount,
      };

  static CartItem fromJson(Map<String, dynamic> j) => CartItem(
        product: Product.fromJson(
          Map<String, dynamic>.from((j['product'] as Map?) ?? const {}),
        ),
        variant: j['variant'] is Map
            ? ProductVariant.fromJson(
                Map<String, dynamic>.from(j['variant'] as Map),
              )
            : null,
        selectedModifiers: ((j['selectedModifiers'] as List?) ?? const [])
            .whereType()
            .map((m) => ModifierOption.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        quantity: (j['quantity'] as num?)?.toDouble() ?? 1,
        note: '${j['note'] ?? ''}',
        itemDiscount: (j['itemDiscount'] as num?)?.toDouble() ?? 0,
      );
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String tier;
  int points;
  double totalSpent;
  int visits;
  String notes;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.email = '',
    this.tier = 'Regular',
    this.points = 0,
    this.totalSpent = 0,
    this.visits = 0,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'tier': tier,
        'points': points,
        'totalSpent': totalSpent,
        'visits': visits,
        'notes': notes,
      };

  static Customer fromJson(Map<String, dynamic> j) => Customer(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        email: '${j['email'] ?? ''}',
        tier: '${j['tier'] ?? 'Regular'}',
        points: (j['points'] as num?)?.toInt() ?? 0,
        totalSpent: (j['totalSpent'] as num?)?.toDouble() ?? 0,
        visits: (j['visits'] as num?)?.toInt() ?? 0,
        notes: '${j['notes'] ?? ''}',
      );
}

class DiscountRule {
  final String id;
  final String name;
  final bool isPercent;
  final double value;
  final String? promoCode;
  final double minSubtotal;
  bool active;

  DiscountRule({
    required this.id,
    required this.name,
    required this.isPercent,
    required this.value,
    this.promoCode,
    this.minSubtotal = 0,
    this.active = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isPercent': isPercent,
        'value': value,
        'promoCode': promoCode,
        'minSubtotal': minSubtotal,
        'active': active,
      };

  static DiscountRule fromJson(Map<String, dynamic> j) => DiscountRule(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        isPercent: j['isPercent'] != false,
        value: (j['value'] as num?)?.toDouble() ?? 0,
        promoCode: j['promoCode'] == null ? null : '${j['promoCode']}',
        minSubtotal: (j['minSubtotal'] as num?)?.toDouble() ?? 0,
        active: j['active'] != false,
      );
}

class PaymentSplit {
  final String method;
  final double amount;
  final String reference;

  PaymentSplit({
    required this.method,
    required this.amount,
    this.reference = '',
  });

  Map<String, dynamic> toJson() => {
        'method': method,
        'amount': amount,
        'reference': reference,
      };

  static PaymentSplit fromJson(Map<String, dynamic> j) => PaymentSplit(
        method: '${j['method'] ?? 'Cash'}',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        reference: '${j['reference'] ?? ''}',
      );
}

class SaleRecord {
  final String id;
  final String storeId;
  final DateTime timestamp;
  final String cashierName;
  final String orderType;
  final String? tableOrBuzzer;
  final Customer? customer;
  final List<CartItem> items;
  final double subtotal;
  final double discountAmount;
  final double pointsRedeemedValue;
  final double taxAmount;
  final double serviceCharge;
  final double total;
  final double totalCost;
  final List<PaymentSplit> payments;
  final double amountTendered;
  final double changeDue;
  bool refunded;
  String? refundReason;
  DateTime? refundedAt;

  SaleRecord({
    required this.id,
    required this.storeId,
    required this.timestamp,
    required this.cashierName,
    required this.orderType,
    this.tableOrBuzzer,
    this.customer,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.pointsRedeemedValue,
    required this.taxAmount,
    required this.serviceCharge,
    required this.total,
    required this.totalCost,
    required this.payments,
    required this.amountTendered,
    required this.changeDue,
    this.refunded = false,
    this.refundReason,
    this.refundedAt,
  });

  double get grossProfit => total - taxAmount - totalCost;
  String get primaryPaymentMethod =>
      payments.length > 1 ? 'Split (${payments.length})' : payments.first.method;

  Map<String, dynamic> toJson() => {
        'id': id,
        'storeId': storeId,
        'timestamp': timestamp.toIso8601String(),
        'cashierName': cashierName,
        'orderType': orderType,
        'tableOrBuzzer': tableOrBuzzer,
        'customer': customer?.toJson(),
        'items': items.map((e) => e.toJson()).toList(),
        'subtotal': subtotal,
        'discountAmount': discountAmount,
        'pointsRedeemedValue': pointsRedeemedValue,
        'taxAmount': taxAmount,
        'serviceCharge': serviceCharge,
        'total': total,
        'totalCost': totalCost,
        'payments': payments.map((p) => p.toJson()).toList(),
        'amountTendered': amountTendered,
        'changeDue': changeDue,
        'refunded': refunded,
        'refundReason': refundReason,
        'refundedAt': refundedAt?.toIso8601String(),
      };

  static SaleRecord fromJson(Map<String, dynamic> j) => SaleRecord(
        id: '${j['id'] ?? ''}',
        storeId: '${j['storeId'] ?? 'store-1'}',
        timestamp:
            DateTime.tryParse('${j['timestamp'] ?? ''}') ?? DateTime.now(),
        cashierName: '${j['cashierName'] ?? ''}',
        orderType: '${j['orderType'] ?? 'Dine-In'}',
        tableOrBuzzer:
            j['tableOrBuzzer'] == null ? null : '${j['tableOrBuzzer']}',
        customer: j['customer'] is Map
            ? Customer.fromJson(
                Map<String, dynamic>.from(j['customer'] as Map),
              )
            : null,
        items: ((j['items'] as List?) ?? const [])
            .whereType()
            .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        subtotal: (j['subtotal'] as num?)?.toDouble() ?? 0,
        discountAmount: (j['discountAmount'] as num?)?.toDouble() ?? 0,
        pointsRedeemedValue:
            (j['pointsRedeemedValue'] as num?)?.toDouble() ?? 0,
        taxAmount: (j['taxAmount'] as num?)?.toDouble() ?? 0,
        serviceCharge: (j['serviceCharge'] as num?)?.toDouble() ?? 0,
        total: (j['total'] as num?)?.toDouble() ?? 0,
        totalCost: (j['totalCost'] as num?)?.toDouble() ?? 0,
        payments: ((j['payments'] as List?) ?? const [])
            .whereType()
            .map((p) => PaymentSplit.fromJson(Map<String, dynamic>.from(p)))
            .toList(),
        amountTendered: (j['amountTendered'] as num?)?.toDouble() ?? 0,
        changeDue: (j['changeDue'] as num?)?.toDouble() ?? 0,
        refunded: j['refunded'] == true,
        refundReason:
            j['refundReason'] == null ? null : '${j['refundReason']}',
        refundedAt: j['refundedAt'] == null
            ? null
            : DateTime.tryParse('${j['refundedAt']}'),
      );
}

class ParkedCart {
  final String id;
  final String label;
  final String orderType;
  final Customer? customer;
  final List<CartItem> items;
  final DateTime savedAt;
  final String? source;
  final String? orderNote;

  ParkedCart({
    required this.id,
    required this.label,
    required this.orderType,
    this.customer,
    required this.items,
    required this.savedAt,
    this.source,
    this.orderNote,
  });

  double get total => items.fold(0, (s, i) => s + i.lineSubtotal);

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'orderType': orderType,
        'customer': customer?.toJson(),
        'items': items.map((e) => e.toJson()).toList(),
        'savedAt': savedAt.toIso8601String(),
        'source': source,
        'orderNote': orderNote,
      };

  static ParkedCart fromJson(Map<String, dynamic> j) => ParkedCart(
        id: '${j['id'] ?? ''}',
        label: '${j['label'] ?? 'Ticket'}',
        orderType: '${j['orderType'] ?? 'Dine-In'}',
        customer: j['customer'] is Map
            ? Customer.fromJson(
                Map<String, dynamic>.from(j['customer'] as Map),
              )
            : null,
        items: ((j['items'] as List?) ?? const [])
            .whereType()
            .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        savedAt: DateTime.tryParse('${j['savedAt'] ?? ''}') ?? DateTime.now(),
        source: j['source'] == null ? null : '${j['source']}',
        orderNote: j['orderNote'] == null ? null : '${j['orderNote']}',
      );
}

class KitchenTicket {
  final String id;
  final String saleId;
  final String orderType;
  final String label;
  final DateTime createdAt;
  final List<CartItem> items;
  String status;

  KitchenTicket({
    required this.id,
    required this.saleId,
    required this.orderType,
    required this.label,
    required this.createdAt,
    required this.items,
    this.status = 'Queued',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'saleId': saleId,
        'orderType': orderType,
        'label': label,
        'createdAt': createdAt.toIso8601String(),
        'items': items.map((e) => e.toJson()).toList(),
        'status': status,
      };

  static KitchenTicket fromJson(Map<String, dynamic> j) => KitchenTicket(
        id: '${j['id'] ?? ''}',
        saleId: '${j['saleId'] ?? ''}',
        orderType: '${j['orderType'] ?? 'Dine-In'}',
        label: '${j['label'] ?? ''}',
        createdAt:
            DateTime.tryParse('${j['createdAt'] ?? ''}') ?? DateTime.now(),
        items: ((j['items'] as List?) ?? const [])
            .whereType()
            .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        status: '${j['status'] ?? 'Queued'}',
      );
}

class CashDrawerMovement {
  final DateTime timestamp;
  final String type;
  final double amount;
  final String reason;
  final String user;

  CashDrawerMovement({
    required this.timestamp,
    required this.type,
    required this.amount,
    required this.reason,
    required this.user,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'type': type,
        'amount': amount,
        'reason': reason,
        'user': user,
      };

  static CashDrawerMovement fromJson(Map<String, dynamic> j) =>
      CashDrawerMovement(
        timestamp:
            DateTime.tryParse('${j['timestamp'] ?? ''}') ?? DateTime.now(),
        type: '${j['type'] ?? 'Pay In'}',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        reason: '${j['reason'] ?? ''}',
        user: '${j['user'] ?? ''}',
      );
}

class ShiftSession {
  final String id;
  final String storeId;
  final String openedBy;
  final DateTime openedAt;
  final double openingFloat;
  DateTime? closedAt;
  String? closedBy;
  double? countedCash;
  final List<CashDrawerMovement> movements;

  ShiftSession({
    required this.id,
    required this.storeId,
    required this.openedBy,
    required this.openedAt,
    required this.openingFloat,
    this.closedAt,
    this.closedBy,
    this.countedCash,
    List<CashDrawerMovement>? movements,
  }) : movements = movements ?? [];

  bool get isOpen => closedAt == null;

  double get netMovements => movements.fold(
        0,
        (s, m) => s + (m.type == 'Pay Out' ? -m.amount : m.amount),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'storeId': storeId,
        'openedBy': openedBy,
        'openedAt': openedAt.toIso8601String(),
        'openingFloat': openingFloat,
        'closedAt': closedAt?.toIso8601String(),
        'closedBy': closedBy,
        'countedCash': countedCash,
        'movements': movements.map((m) => m.toJson()).toList(),
      };

  static ShiftSession fromJson(Map<String, dynamic> j) => ShiftSession(
        id: '${j['id'] ?? ''}',
        storeId: '${j['storeId'] ?? 'store-1'}',
        openedBy: '${j['openedBy'] ?? ''}',
        openedAt:
            DateTime.tryParse('${j['openedAt'] ?? ''}') ?? DateTime.now(),
        openingFloat: (j['openingFloat'] as num?)?.toDouble() ?? 0,
        closedAt: j['closedAt'] == null
            ? null
            : DateTime.tryParse('${j['closedAt']}'),
        closedBy: j['closedBy'] == null ? null : '${j['closedBy']}',
        countedCash: (j['countedCash'] as num?)?.toDouble(),
        movements: ((j['movements'] as List?) ?? const [])
            .whereType()
            .map(
              (m) => CashDrawerMovement.fromJson(Map<String, dynamic>.from(m)),
            )
            .toList(),
      );
}

class StockAdjustment {
  final DateTime timestamp;
  final String productId;
  final String productName;
  final int delta;
  final String reason;
  final String user;

  StockAdjustment({
    required this.timestamp,
    required this.productId,
    required this.productName,
    required this.delta,
    required this.reason,
    required this.user,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'productId': productId,
        'productName': productName,
        'delta': delta,
        'reason': reason,
        'user': user,
      };

  static StockAdjustment fromJson(Map<String, dynamic> j) => StockAdjustment(
        timestamp:
            DateTime.tryParse('${j['timestamp'] ?? ''}') ?? DateTime.now(),
        productId: '${j['productId'] ?? ''}',
        productName: '${j['productName'] ?? ''}',
        delta: (j['delta'] as num?)?.toInt() ?? 0,
        reason: '${j['reason'] ?? ''}',
        user: '${j['user'] ?? ''}',
      );
}

class Supplier {
  final String id;
  final String name;
  final String contact;
  final String phone;
  final String email;
  final String terms;

  Supplier({
    required this.id,
    required this.name,
    required this.contact,
    required this.phone,
    this.email = '',
    this.terms = 'Net 15',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'contact': contact,
        'phone': phone,
        'email': email,
        'terms': terms,
      };

  static Supplier fromJson(Map<String, dynamic> j) => Supplier(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        contact: '${j['contact'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        email: '${j['email'] ?? ''}',
        terms: '${j['terms'] ?? 'Net 15'}',
      );
}

class PurchaseOrderLine {
  final String productId;
  final String productName;
  final int qtyOrdered;
  int qtyReceived;
  final double unitCost;

  PurchaseOrderLine({
    required this.productId,
    required this.productName,
    required this.qtyOrdered,
    this.qtyReceived = 0,
    required this.unitCost,
  });

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'productName': productName,
        'qtyOrdered': qtyOrdered,
        'qtyReceived': qtyReceived,
        'unitCost': unitCost,
      };

  static PurchaseOrderLine fromJson(Map<String, dynamic> j) =>
      PurchaseOrderLine(
        productId: '${j['productId'] ?? ''}',
        productName: '${j['productName'] ?? ''}',
        qtyOrdered: (j['qtyOrdered'] as num?)?.toInt() ?? 0,
        qtyReceived: (j['qtyReceived'] as num?)?.toInt() ?? 0,
        unitCost: (j['unitCost'] as num?)?.toDouble() ?? 0,
      );
}

class PurchaseOrder {
  final String id;
  final String supplierId;
  final String supplierName;
  final DateTime createdAt;
  String status;
  final List<PurchaseOrderLine> lines;

  PurchaseOrder({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.createdAt,
    this.status = 'Ordered',
    required this.lines,
  });

  double get totalCost =>
      lines.fold(0, (s, l) => s + l.qtyOrdered * l.unitCost);

  Map<String, dynamic> toJson() => {
        'id': id,
        'supplierId': supplierId,
        'supplierName': supplierName,
        'createdAt': createdAt.toIso8601String(),
        'status': status,
        'lines': lines.map((l) => l.toJson()).toList(),
      };

  static PurchaseOrder fromJson(Map<String, dynamic> j) => PurchaseOrder(
        id: '${j['id'] ?? ''}',
        supplierId: '${j['supplierId'] ?? ''}',
        supplierName: '${j['supplierName'] ?? ''}',
        createdAt:
            DateTime.tryParse('${j['createdAt'] ?? ''}') ?? DateTime.now(),
        status: '${j['status'] ?? 'Ordered'}',
        lines: ((j['lines'] as List?) ?? const [])
            .whereType()
            .map(
              (l) => PurchaseOrderLine.fromJson(Map<String, dynamic>.from(l)),
            )
            .toList(),
      );
}

class PrinterDevice {
  final String id;
  String name;
  String interfaceType;
  String address;
  String role;
  int paperWidthMm;
  bool autoCut;
  bool openCashDrawer;
  bool enabled;

  PrinterDevice({
    required this.id,
    required this.name,
    required this.interfaceType,
    required this.address,
    required this.role,
    this.paperWidthMm = 58,
    this.autoCut = true,
    this.openCashDrawer = true,
    this.enabled = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'interfaceType': interfaceType,
        'address': address,
        'role': role,
        'paperWidthMm': paperWidthMm,
        'autoCut': autoCut,
        'openCashDrawer': openCashDrawer,
        'enabled': enabled,
      };

  static PrinterDevice fromJson(Map<String, dynamic> j) => PrinterDevice(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        interfaceType: '${j['interfaceType'] ?? 'Bluetooth'}',
        address: '${j['address'] ?? ''}',
        role: '${j['role'] ?? 'Receipt + Drawer'}',
        paperWidthMm: (j['paperWidthMm'] as num?)?.toInt() ?? 58,
        autoCut: j['autoCut'] != false,
        openCashDrawer: j['openCashDrawer'] != false,
        enabled: j['enabled'] != false,
      );
}

class AuditLogEntry {
  final DateTime timestamp;
  final String user;
  final String action;
  final String detail;

  AuditLogEntry({
    required this.timestamp,
    required this.user,
    required this.action,
    required this.detail,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'user': user,
        'action': action,
        'detail': detail,
      };

  static AuditLogEntry fromJson(Map<String, dynamic> j) => AuditLogEntry(
        timestamp:
            DateTime.tryParse('${j['timestamp'] ?? ''}') ?? DateTime.now(),
        user: '${j['user'] ?? ''}',
        action: '${j['action'] ?? ''}',
        detail: '${j['detail'] ?? ''}',
      );
}

class IntegrationSettings {
  bool mayaEnabled;
  String mayaEnvironment;
  String mayaPublicKey;
  String mayaSecretKey;
  String mayaWebhookSecret;

  bool ecpayEnabled;
  String ecpayMerchantId;
  String ecpayTerminalId;
  String ecpaySecretKey;
  String ecpayCallbackUrl;

  bool gcashEnabled;
  String gcashAppId;
  String gcashMerchantId;
  String gcashPublicKey;
  String gcashPrivateKey;

  IntegrationSettings({
    this.mayaEnabled = true,
    this.mayaEnvironment = 'Sandbox',
    this.mayaPublicKey = '',
    this.mayaSecretKey = '',
    this.mayaWebhookSecret = '',
    this.ecpayEnabled = true,
    this.ecpayMerchantId = '',
    this.ecpayTerminalId = '',
    this.ecpaySecretKey = '',
    this.ecpayCallbackUrl = '',
    this.gcashEnabled = true,
    this.gcashAppId = '',
    this.gcashMerchantId = '',
    this.gcashPublicKey = '',
    this.gcashPrivateKey = '',
  });

  Map<String, dynamic> toJson() => {
        'mayaEnabled': mayaEnabled,
        'mayaEnvironment': mayaEnvironment,
        'mayaPublicKey': mayaPublicKey,
        'mayaSecretKey': mayaSecretKey,
        'mayaWebhookSecret': mayaWebhookSecret,
        'ecpayEnabled': ecpayEnabled,
        'ecpayMerchantId': ecpayMerchantId,
        'ecpayTerminalId': ecpayTerminalId,
        'ecpaySecretKey': ecpaySecretKey,
        'ecpayCallbackUrl': ecpayCallbackUrl,
        'gcashEnabled': gcashEnabled,
        'gcashAppId': gcashAppId,
        'gcashMerchantId': gcashMerchantId,
        'gcashPublicKey': gcashPublicKey,
        'gcashPrivateKey': gcashPrivateKey,
      };

  static IntegrationSettings fromJson(Map<String, dynamic> j) =>
      IntegrationSettings(
        mayaEnabled: j['mayaEnabled'] != false,
        mayaEnvironment: '${j['mayaEnvironment'] ?? 'Sandbox'}',
        mayaPublicKey: '${j['mayaPublicKey'] ?? ''}',
        mayaSecretKey: '${j['mayaSecretKey'] ?? ''}',
        mayaWebhookSecret: '${j['mayaWebhookSecret'] ?? ''}',
        ecpayEnabled: j['ecpayEnabled'] != false,
        ecpayMerchantId: '${j['ecpayMerchantId'] ?? ''}',
        ecpayTerminalId: '${j['ecpayTerminalId'] ?? ''}',
        ecpaySecretKey: '${j['ecpaySecretKey'] ?? ''}',
        ecpayCallbackUrl: '${j['ecpayCallbackUrl'] ?? ''}',
        gcashEnabled: j['gcashEnabled'] != false,
        gcashAppId: '${j['gcashAppId'] ?? ''}',
        gcashMerchantId: '${j['gcashMerchantId'] ?? ''}',
        gcashPublicKey: '${j['gcashPublicKey'] ?? ''}',
        gcashPrivateKey: '${j['gcashPrivateKey'] ?? ''}',
      );
}

class StorageSettings {
  String provider;
  String region;
  String bucket;
  String endpointUrl;
  String accessKeyId;
  String secretAccessKey;
  double pricePerGbMonthly;
  bool autoArchiveClosedShifts;
  bool autoBackupReceipts;
  int localTransactionCount;
  DateTime? lastSyncAt;
  String lastSyncStatus;

  StorageSettings({
    this.provider = 'Firebase Firestore',
    this.region = 'ap-southeast-1 (Singapore)',
    this.bucket = 'zirtech-pos-primary',
    this.endpointUrl = 'https://firestore.googleapis.com/v1/projects/zirtech-pos',
    this.accessKeyId = '',
    this.secretAccessKey = '',
    this.pricePerGbMonthly = 35.0,
    this.autoArchiveClosedShifts = true,
    this.autoBackupReceipts = true,
    this.localTransactionCount = 0,
    this.lastSyncAt,
    this.lastSyncStatus = 'Connected · Live sync active',
  });

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'region': region,
        'bucket': bucket,
        'endpointUrl': endpointUrl,
        'accessKeyId': accessKeyId,
        'secretAccessKey': secretAccessKey,
        'pricePerGbMonthly': pricePerGbMonthly,
        'autoArchiveClosedShifts': autoArchiveClosedShifts,
        'autoBackupReceipts': autoBackupReceipts,
        'localTransactionCount': localTransactionCount,
        'lastSyncAt': lastSyncAt?.toIso8601String(),
        'lastSyncStatus': lastSyncStatus,
      };

  static StorageSettings fromJson(Map<String, dynamic> j) => StorageSettings(
        provider: '${j['provider'] ?? 'Firebase Firestore'}',
        region: '${j['region'] ?? 'ap-southeast-1 (Singapore)'}',
        bucket: '${j['bucket'] ?? 'zirtech-pos-primary'}',
        endpointUrl:
            '${j['endpointUrl'] ?? 'https://firestore.googleapis.com/v1/projects/zirtech-pos'}',
        accessKeyId: '${j['accessKeyId'] ?? ''}',
        secretAccessKey: '${j['secretAccessKey'] ?? ''}',
        pricePerGbMonthly: (j['pricePerGbMonthly'] as num?)?.toDouble() ?? 35.0,
        autoArchiveClosedShifts: j['autoArchiveClosedShifts'] != false,
        autoBackupReceipts: j['autoBackupReceipts'] != false,
        localTransactionCount:
            (j['localTransactionCount'] as num?)?.toInt() ?? 0,
        lastSyncAt: j['lastSyncAt'] == null
            ? null
            : DateTime.tryParse('${j['lastSyncAt']}'),
        lastSyncStatus:
            '${j['lastSyncStatus'] ?? 'Connected · Live sync active'}',
      );
}

class StoragePaymentRequest {
  final String id;
  final String storeId;
  final String storeName;
  final String ownerName;
  final String ownerEmail;
  final String referenceCode;
  final double requestedGb;
  final double amount;
  final String paymentMethod;
  final String? receiptImagePath;
  final String? receiptImageBase64;
  final DateTime submittedAt;
  String status;
  String? adminNote;
  DateTime? reviewedAt;

  StoragePaymentRequest({
    required this.id,
    required this.storeId,
    required this.storeName,
    this.ownerName = '',
    this.ownerEmail = '',
    this.referenceCode = '',
    required this.requestedGb,
    required this.amount,
    required this.paymentMethod,
    this.receiptImagePath,
    this.receiptImageBase64,
    required this.submittedAt,
    this.status = 'Pending',
    this.adminNote,
    this.reviewedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'storeId': storeId,
        'storeName': storeName,
        'ownerName': ownerName,
        'ownerEmail': ownerEmail,
        'referenceCode': referenceCode,
        'requestedGb': requestedGb,
        'amount': amount,
        'paymentMethod': paymentMethod,
        'receiptImagePath': receiptImagePath,
        'receiptImageBase64': receiptImageBase64,
        'submittedAt': submittedAt.toIso8601String(),
        'status': status,
        'adminNote': adminNote,
        'reviewedAt': reviewedAt?.toIso8601String(),
      };

  static StoragePaymentRequest fromJson(Map<String, dynamic> j) =>
      StoragePaymentRequest(
        id: '${j['id'] ?? ''}',
        storeId: '${j['storeId'] ?? ''}',
        storeName: '${j['storeName'] ?? ''}',
        ownerName: '${j['ownerName'] ?? ''}',
        ownerEmail: '${j['ownerEmail'] ?? ''}',
        referenceCode: '${j['referenceCode'] ?? ''}',
        requestedGb: (j['requestedGb'] as num?)?.toDouble() ?? 1.0,
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        paymentMethod: '${j['paymentMethod'] ?? 'GCash'}',
        receiptImagePath:
            j['receiptImagePath'] == null ? null : '${j['receiptImagePath']}',
        receiptImageBase64: j['receiptImageBase64'] == null
            ? null
            : '${j['receiptImageBase64']}',
        submittedAt:
            DateTime.tryParse('${j['submittedAt'] ?? ''}') ?? DateTime.now(),
        status: '${j['status'] ?? 'Pending'}',
        adminNote: j['adminNote'] == null ? null : '${j['adminNote']}',
        reviewedAt: j['reviewedAt'] == null
            ? null
            : DateTime.tryParse('${j['reviewedAt']}'),
      );
}

class GeneratedLicense {
  final String key;
  final String planName;
  final int durationDays;
  final DateTime createdAt;
  String? assignedStoreId;
  String? assignedStoreName;
  DateTime? redeemedAt;
  DateTime? expiresAt;

  GeneratedLicense({
    required this.key,
    required this.planName,
    required this.durationDays,
    required this.createdAt,
    this.assignedStoreId,
    this.assignedStoreName,
    this.redeemedAt,
    this.expiresAt,
  });

  bool get isRedeemed => redeemedAt != null;
  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  Map<String, dynamic> toJson() => {
        'key': key,
        'planName': planName,
        'durationDays': durationDays,
        'createdAt': createdAt.toIso8601String(),
        'assignedStoreId': assignedStoreId,
        'assignedStoreName': assignedStoreName,
        'redeemedAt': redeemedAt?.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
      };

  static GeneratedLicense fromJson(Map<String, dynamic> j) => GeneratedLicense(
        key: '${j['key'] ?? ''}',
        planName: '${j['planName'] ?? 'Monthly'}',
        durationDays: (j['durationDays'] as num?)?.toInt() ?? 30,
        createdAt:
            DateTime.tryParse('${j['createdAt'] ?? ''}') ?? DateTime.now(),
        assignedStoreId:
            j['assignedStoreId'] == null ? null : '${j['assignedStoreId']}',
        assignedStoreName: j['assignedStoreName'] == null
            ? null
            : '${j['assignedStoreName']}',
        redeemedAt: j['redeemedAt'] == null
            ? null
            : DateTime.tryParse('${j['redeemedAt']}'),
        expiresAt: j['expiresAt'] == null
            ? null
            : DateTime.tryParse('${j['expiresAt']}'),
      );
}

class Esp32ScaleClient {
  String ip;
  int port;
  bool enabled;
  bool connected = false;
  double liveWeightKg = 0.0;
  bool stable = false;
  String statusMessage = 'Idle';
  Timer? _timer;
  final VoidCallback onUpdate;

  Esp32ScaleClient({
    required this.ip,
    required this.port,
    required this.enabled,
    required this.onUpdate,
  });

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (!enabled) {
        if (connected) {
          connected = false;
          statusMessage = 'Disabled';
          onUpdate();
        }
        return;
      }
      _poll();
    });
  }

  Future<void> _poll() async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(milliseconds: 500);
      final req = await client.getUrl(Uri.parse('http://$ip:$port/weight'));
      final res = await req.close().timeout(const Duration(milliseconds: 600));
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        liveWeightKg = (decoded['weight_kg'] as num?)?.toDouble() ??
            ((decoded['weight_g'] as num?)?.toDouble() ?? 0) / 1000.0;
        stable = decoded['stable'] == true;
        connected = true;
        statusMessage = stable ? 'Connected · Stable' : 'Connected · Reading';
        onUpdate();
      }
    } catch (_) {
      if (connected || statusMessage != 'Offline (Manual weight ready)') {
        connected = false;
        statusMessage = 'Offline (Manual weight ready)';
        onUpdate();
      }
    }
  }

  Future<bool> sendCommand(String path) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(milliseconds: 700);
      final req = await client.getUrl(Uri.parse('http://$ip:$port/$path'));
      await req.close().timeout(const Duration(milliseconds: 800));
      client.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _timer?.cancel();
  }
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  String currencySymbol = '₱';
  bool darkMode = false;
  bool compactGrid = false;
  bool soundEffects = true;
  bool taxEnabled = true;
  bool taxInclusive = true;
  double taxRate = 0.12;
  bool serviceChargeEnabled = false;
  double serviceChargeRate = 0.10;
  double pointsPerCurrency = 0.05;
  double pointRedemptionValue = 1.0;
  String activeOrderType = 'Dine-In';
  String tableOrBuzzer = 'T-01';
  int nextReceiptNumber = 1042;
  int autoLockMinutes = 5;
  bool posLocked = false;
  DateTime lastInteraction = DateTime.now();
  Timer? posLockTimer;

  bool firebaseOnline = false;
  String firebaseStatus = 'Initializing Firebase...';
  DateTime? lastFirebaseSyncAt;
  int pendingOutboxCount = 0;
  Timer? _outboxRetryTimer;

  String activeStoreId = 'store-1';
  late final List<StoreLocation> stores;
  final List<StoreOwnerAccount> storeOwnerAccounts = [];
  StoreOwnerAccount? activeStoreOwner;
  late UserAccount currentUser;
  late final List<UserAccount> users;

  late final List<Product> products;
  late final List<Customer> customers;
  late final List<DiscountRule> discounts;
  late final List<Supplier> suppliers;
  late final List<PrinterDevice> printers;
  final List<CartItem> cart = [];
  final List<ParkedCart> parkedCarts = [];
  final List<SaleRecord> sales = [];
  final List<KitchenTicket> kitchenTickets = [];
  final List<ShiftSession> shifts = [];
  final List<StockAdjustment> adjustments = [];
  final List<PurchaseOrder> purchaseOrders = [];
  final List<AuditLogEntry> auditLogs = [];
  final IntegrationSettings integrations = IntegrationSettings();
  final StorageSettings storageSettings = StorageSettings();
  final List<StoragePaymentRequest> paymentRequests = [];
  final List<GeneratedLicense> generatedLicenses = [];
  final List> _pendingOutbox = [];
  final Map<String, Future<void>> _localJournalWrites = {};
  final Set<String> _cloudAcknowledgedSaleKeys = <String>{};
  bool _localSalesLoading = false;
  bool _localSalesLoaded = false;

  Customer? selectedCustomer;
  DiscountRule? selectedDiscount;
  int pointsToRedeem = 0;
  String selectedCategory = 'All';
  String searchQuery = '';
  bool showFavoritesOnly = false;
  final Set<String> favoriteProductIds = {};

  Esp32ScaleClient? _scaleClient;
  final BluetoothScaleService bluetoothScale = BluetoothScaleService();
  final CustomerDisplayService customerDisplay = CustomerDisplayService();
  final NativeCustomerDisplayService nativeCustomerDisplay =
      NativeCustomerDisplayService();

  bool _kioskMode = false;
  bool get kioskMode => _kioskMode;
  set kioskMode(bool v) {
    if (_kioskMode == v) return;
    _kioskMode = v;
    notifyListeners();
  }

  static const String _localSnapshotPrefsKey = 'zirtech_pos_local_snapshot_v1';
  static const String _localSnapshotFileName = 'zirtech_pos_local_snapshot_v1.json';
  bool _restoringSnapshot = false;
  bool _snapshotLoaded = false;
  bool _saveInFlight = false;
  bool _saveAgain = false;
  Timer? _firestoreSyncDebounce;
  Timer? _cartSnapshotRestoreTimer;
  final Set<String> _recentLocalSaleIds = {};

  StreamSubscription<QuerySnapshot>>?
      _productSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _purchaseOrderSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _adjustmentSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _saleSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _kioskOrderSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _licenseSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _paymentRequestSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _storeSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _storeOwnerSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _staffSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _customerSyncSubscription;
  StreamSubscription<QuerySnapshot>>?
      _shiftSyncSubscription;
  String? _syncedStoreId;

  AppState() {
    stores = [
      StoreLocation(
        id: 'store-1',
        name: 'Zirtech Flagship Branch',
        address: 'Ortigas Center, Pasig City, Metro Manila',
        tin: '418-902-771-000',
        phone: '+63 917 880 1201',
        storageQuotaMb: 2048.0,
        storageUsedMb: 42.5,
      ),
      StoreLocation(
        id: 'store-2',
        name: 'Zirtech BGC Kiosk',
        address: 'High Street South, Taguig City',
        tin: '418-902-771-001',
        phone: '+63 917 880 1202',
        storageQuotaMb: 50.0,
        storageUsedMb: 0.0,
      ),
    ];

    users = [
      UserAccount(
        id: 'u-1',
        name: 'Mervin (Owner)',
        pin: '1234',
        role: StaffRole.owner,
        permissions: const ['all'],
      ),
      UserAccount(
        id: 'u-admin',
        name: 'Super Admin',
        pin: '9999',
        role: StaffRole.admin,
        permissions: const ['all'],
      ),
      UserAccount(
        id: 'u-2',
        name: 'Bea (Manager)',
        pin: '2222',
        role: StaffRole.manager,
        permissions: const [
          'pos.sell',
          'pos.discount',
          'pos.refund',
          'pos.drawer',
          'inventory.edit',
          'reports.view',
          'shift.manage',
        ],
      ),
      UserAccount(
        id: 'u-3',
        name: 'Carlo (Cashier)',
        pin: '1111',
        role: StaffRole.cashier,
        permissions: const ['pos.sell', 'shift.manage'],
      ),
    ];
    currentUser = users.first;

    products = [];
    customers = [];
    discounts = [];

    suppliers = [
      Supplier(
        id: 'sup-1',
        name: 'Benguet Highland Roasters',
        contact: 'J. Mendoza',
        phone: '+63 917 300 4411',
        email: 'orders@benguetroast.ph',
        terms: 'Net 15',
      ),
      Supplier(
        id: 'sup-2',
        name: 'Metro Dairy & Bakery Supply',
        contact: 'K. Ramos',
        phone: '+63 918 441 9900',
        email: 'supply@metrodairy.ph',
        terms: 'COD',
      ),
    ];

    printers = [
      PrinterDevice(
        id: 'prn-1',
        name: 'Sunmi / Built-in POS Thermal (58mm)',
        interfaceType: 'Bluetooth',
        address: 'BT:00:11:22:33:44:55',
        role: 'Receipt + Drawer',
        paperWidthMm: 58,
      ),
      PrinterDevice(
        id: 'prn-2',
        name: 'Kitchen Order Printer (80mm LAN)',
        interfaceType: 'LAN / Wi-Fi',
        address: '192.168.1.210:9100',
        role: 'Kitchen',
        paperWidthMm: 80,
        openCashDrawer: false,
      ),
    ];

    shifts.add(
      ShiftSession(
        id: 'SH-101',
        storeId: activeStoreId,
        openedBy: currentUser.name,
        openedAt: DateTime.now().subtract(const Duration(hours: 3, minutes: 20)),
        openingFloat: 3000.0,
        movements: [
          CashDrawerMovement(
            timestamp: DateTime.now().subtract(const Duration(hours: 2)),
            type: 'Pay Out',
            amount: 250,
            reason: 'Ice & delivery petty cash',
            user: 'Mervin (Owner)',
          ),
        ],
      ),
    );

    _scaleClient = Esp32ScaleClient(
      ip: '192.168.4.1',
      port: 80,
      enabled: true,
      onUpdate: notifyListeners,
    )..start();

    bluetoothScale.addListener(() {
      if (bluetoothScale.connected) {
        notifyListeners();
      }
    });

    WidgetsBinding.instance.addObserver(this);
    _startAutoLockMonitor();
    _initLocalStorage();
    _initFirebase();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    posLockTimer?.cancel();
    _outboxRetryTimer?.cancel();
    _firestoreSyncDebounce?.cancel();
    _cartSnapshotRestoreTimer?.cancel();
    _productSyncSubscription?.cancel();
    _purchaseOrderSyncSubscription?.cancel();
    _adjustmentSyncSubscription?.cancel();
    _saleSyncSubscription?.cancel();
    _kioskOrderSyncSubscription?.cancel();
    _licenseSyncSubscription?.cancel();
    _paymentRequestSyncSubscription?.cancel();
    _storeSyncSubscription?.cancel();
    _storeOwnerSyncSubscription?.cancel();
    _staffSyncSubscription?.cancel();
    _customerSyncSubscription?.cancel();
    _shiftSyncSubscription?.cancel();
    _scaleClient?.dispose();
    bluetoothScale.dispose();
    customerDisplay.dispose();
    nativeCustomerDisplay.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(saveLocalSnapshot());
    }
  }

  Future<void> _initLocalStorage() async {
    await loadLocalSnapshot();
    await _loadLocalSales();
    unawaited(_syncStoreCollectionsFromCloud());
    _syncPurchasingListeners();
  }

  String _userScopeKey() {
    final ownerId = activeStoreOwner?.id.trim() ?? '';
    if (ownerId.isNotEmpty) return 'owner_$ownerId';
    if (currentUser.role == StaffRole.owner) {
      return 'staff_${currentUser.id.trim()}';
    }
    final staffStoreId = currentUser.storeId?.trim() ?? '';
    if (staffStoreId.isNotEmpty) {
      final matchingStore =
          stores.where((s) => s.id == staffStoreId).firstOrNull;
      final storeOwnerId = matchingStore?.ownerAccountId?.trim() ?? '';
      if (storeOwnerId.isNotEmpty) return 'owner_$storeOwnerId';
      return 'store_$staffStoreId';
    }
    return 'admin_${currentUser.id.trim()}';
  }

  String _scopedSnapshotPrefsKey() =>
      '${_localSnapshotPrefsKey}_${_userScopeKey()}';

  String _scopedSnapshotFileName() =>
      'zirtech_pos_local_snapshot_${_userScopeKey()}.json';

  Future<File> _snapshotFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/${_scopedSnapshotFileName()}');
  }

  Future<File> _legacySnapshotFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_localSnapshotFileName');
  }

  Map<String, dynamic> _buildLocalSnapshot() => {
        'version': 1,
        'scopeKey': _userScopeKey(),
        'savedAt': DateTime.now().toIso8601String(),
        'settings': {
          'currencySymbol': currencySymbol,
          'darkMode': darkMode,
          'compactGrid': compactGrid,
          'soundEffects': soundEffects,
          'taxEnabled': taxEnabled,
          'taxInclusive': taxInclusive,
          'taxRate': taxRate,
          'serviceChargeEnabled': serviceChargeEnabled,
          'serviceChargeRate': serviceChargeRate,
          'pointsPerCurrency': pointsPerCurrency,
          'pointRedemptionValue': pointRedemptionValue,
          'activeOrderType': activeOrderType,
          'tableOrBuzzer': tableOrBuzzer,
          'nextReceiptNumber': nextReceiptNumber,
          'autoLockMinutes': autoLockMinutes,
          'activeStoreId': activeStoreId,
          'selectedCategory': selectedCategory,
          'showFavoritesOnly': showFavoritesOnly,
          'favoriteProductIds': favoriteProductIds.toList(),
        },
        'stores': stores.map((s) => s.toJson()).toList(),
        'storeOwnerAccounts': storeOwnerAccounts.map((a) => a.toJson()).toList(),
        'activeStoreOwnerId': activeStoreOwner?.id,
        'currentUserId': currentUser.id,
        'users': users.map((u) => u.toJson()).toList(),
        'products': products.map((p) => p.toJson()).toList(),
        'customers': customers.map((c) => c.toJson()).toList(),
        'discounts': discounts.map((d) => d.toJson()).toList(),
        'suppliers': suppliers.map((s) => s.toJson()).toList(),
        'printers': printers.map((p) => p.toJson()).toList(),
        'cart': cart.map((c) => c.toJson()).toList(),
        'parkedCarts': parkedCarts.map((p) => p.toJson()).toList(),
        'sales': sales.map((s) => s.toJson()).toList(),
        'kitchenTickets': kitchenTickets.map((k) => k.toJson()).toList(),
        'shifts': shifts.map((s) => s.toJson()).toList(),
        'adjustments': adjustments.map((a) => a.toJson()).toList(),
        'purchaseOrders': purchaseOrders.map((p) => p.toJson()).toList(),
        'auditLogs': auditLogs.take(250).map((a) => a.toJson()).toList(),
        'integrations': integrations.toJson(),
        'storageSettings': storageSettings.toJson(),
        'paymentRequests': paymentRequests.map((r) => r.toJson()).toList(),
        'generatedLicenses': generatedLicenses.map((l) => l.toJson()).toList(),
        'selectedCustomerId': selectedCustomer?.id,
        'selectedDiscountId': selectedDiscount?.id,
        'pointsToRedeem': pointsToRedeem,
        'scale': {
          'ip': _scaleClient?.ip ?? '192.168.4.1',
          'port': _scaleClient?.port ?? 80,
          'enabled': _scaleClient?.enabled ?? true,
        },
        'pendingOutbox': List>.from(_pendingOutbox),
      };

  Future<void> saveLocalSnapshot() async {
    if (_restoringSnapshot) return;
    if (_saveInFlight) {
      _saveAgain = true;
      return;
    }
    _saveInFlight = true;
    try {
      final raw = jsonEncode(_buildLocalSnapshot());
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_scopedSnapshotPrefsKey(), raw);
        await prefs.setString(_localSnapshotPrefsKey, raw);
      } catch (_) {}
      try {
        final file = await _snapshotFile();
        await file.writeAsString(raw, flush: true);
        final legacyFile = await _legacySnapshotFile();
        if (legacyFile.path != file.path) {
          await legacyFile.writeAsString(raw, flush: true);
        }
      } catch (_) {}
    } finally {
      _saveInFlight = false;
      if (_saveAgain) {
        _saveAgain = false;
        unawaited(saveLocalSnapshot());
      }
    }
  }

  Future<void> loadLocalSnapshot() async {
    String? raw;
    try {
      final file = await _snapshotFile();
      if (await file.exists()) {
        raw = await file.readAsString();
      } else {
        final legacyFile = await _legacySnapshotFile();
        if (await legacyFile.exists()) {
          raw = await legacyFile.readAsString();
        }
      }
    } catch (_) {}
    if (raw == null || raw.trim().isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        raw = prefs.getString(_scopedSnapshotPrefsKey()) ??
            prefs.getString(_localSnapshotPrefsKey);
      } catch (_) {}
    }
    if (raw == null || raw.trim().isEmpty) {
      _snapshotLoaded = true;
      await saveLocalSnapshot();
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        _snapshotLoaded = true;
        return;
      }
      final snap = Map<String, dynamic>.from(decoded);
      _restoringSnapshot = true;

      final s = snap['settings'] is Map
          ? Map<String, dynamic>.from(snap['settings'] as Map)
          : const <String, dynamic>{};
      if (s['currencySymbol'] != null) {
        currencySymbol = '${s['currencySymbol']}';
      }
      if (s['darkMode'] is bool) darkMode = s['darkMode'] as bool;
      if (s['compactGrid'] is bool) compactGrid = s['compactGrid'] as bool;
      if (s['soundEffects'] is bool) soundEffects = s['soundEffects'] as bool;
      if (s['taxEnabled'] is bool) taxEnabled = s['taxEnabled'] as bool;
      if (s['taxInclusive'] is bool) taxInclusive = s['taxInclusive'] as bool;
      if (s['taxRate'] is num) taxRate = (s['taxRate'] as num).toDouble();
      if (s['serviceChargeEnabled'] is bool) {
        serviceChargeEnabled = s['serviceChargeEnabled'] as bool;
      }
      if (s['serviceChargeRate'] is num) {
        serviceChargeRate = (s['serviceChargeRate'] as num).toDouble();
      }
      if (s['pointsPerCurrency'] is num) {
        pointsPerCurrency = (s['pointsPerCurrency'] as num).toDouble();
      }
      if (s['pointRedemptionValue'] is num) {
        pointRedemptionValue = (s['pointRedemptionValue'] as num).toDouble();
      }
      if (s['activeOrderType'] != null) {
        activeOrderType = '${s['activeOrderType']}';
      }
      if (s['tableOrBuzzer'] != null) tableOrBuzzer = '${s['tableOrBuzzer']}';
      if (s['nextReceiptNumber'] is num) {
        nextReceiptNumber = (s['nextReceiptNumber'] as num).toInt();
      }
      if (s['autoLockMinutes'] is num) {
        autoLockMinutes = (s['autoLockMinutes'] as num).toInt();
      }
      if (s['activeStoreId'] != null) activeStoreId = '${s['activeStoreId']}';
      if (s['selectedCategory'] != null) {
        selectedCategory = '${s['selectedCategory']}';
      }
      if (s['showFavoritesOnly'] is bool) {
        showFavoritesOnly = s['showFavoritesOnly'] as bool;
      }
      if (s['favoriteProductIds'] is List) {
        favoriteProductIds
          ..clear()
          ..addAll(
            (s['favoriteProductIds'] as List).map((e) => '$e'),
          );
      }

      if (snap['stores'] is List) {
        final loaded = (snap['stores'] as List)
            .whereType()
            .map((e) => StoreLocation.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (loaded.isNotEmpty) {
          stores
            ..clear()
            ..addAll(loaded);
        }
      }
      if (!stores.any((st) => st.id == activeStoreId) && stores.isNotEmpty) {
        activeStoreId = stores.first.id;
      }

      if (snap['storeOwnerAccounts'] is List) {
        final loaded = (snap['storeOwnerAccounts'] as List)
            .whereType()
            .map((e) =>
                StoreOwnerAccount.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        storeOwnerAccounts
          ..clear()
          ..addAll(loaded);
      }
      if (snap['activeStoreOwnerId'] != null) {
        final ownerId = '${snap['activeStoreOwnerId']}';
        activeStoreOwner =
            storeOwnerAccounts.where((a) => a.id == ownerId).firstOrNull;
      } else {
        activeStoreOwner = null;
      }

      if (snap['users'] is List) {
        final loaded = (snap['users'] as List)
            .whereType()
            .map((e) => UserAccount.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (loaded.isNotEmpty) {
          users
            ..clear()
            ..addAll(loaded);
        }
      }
      final savedUserId = '${snap['currentUserId'] ?? ''}';
      currentUser = users.firstWhere(
        (u) => u.id == savedUserId,
        orElse: () => users.first,
      );

      if (snap['products'] is List) {
        final loaded = (snap['products'] as List)
            .whereType()
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        products
          ..clear()
          ..addAll(loaded);
      }

      if (snap['customers'] is List) {
        final loaded = (snap['customers'] as List)
            .whereType()
            .map((e) => Customer.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        customers
          ..clear()
          ..addAll(loaded);
      }

      if (snap['discounts'] is List) {
        final loaded = (snap['discounts'] as List)
            .whereType()
            .map((e) => DiscountRule.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        discounts
          ..clear()
          ..addAll(loaded);
      }

      if (snap['suppliers'] is List) {
        final loaded = (snap['suppliers'] as List)
            .whereType()
            .map((e) => Supplier.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (loaded.isNotEmpty) {
          suppliers
            ..clear()
            ..addAll(loaded);
        }
      }

      if (snap['printers'] is List) {
        final loaded = (snap['printers'] as List)
            .whereType()
            .map((e) => PrinterDevice.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (loaded.isNotEmpty) {
          printers
            ..clear()
            ..addAll(loaded);
        }
      }

      if (snap['cart'] is List) {
        cart
          ..clear()
          ..addAll(
            (snap['cart'] as List)
                .whereType()
                .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e))),
          );
      }
      if (snap['parkedCarts'] is List) {
        parkedCarts
          ..clear()
          ..addAll(
            (snap['parkedCarts'] as List)
                .whereType()
                .map((e) => ParkedCart.fromJson(Map<String, dynamic>.from(e))),
          );
      }
      if (snap['sales'] is List) {
        sales
          ..clear()
          ..addAll(
            (snap['sales'] as List)
                .whereType()
                .map((e) => SaleRecord.fromJson(Map<String, dynamic>.from(e))),
          );
      }
      if (snap['kitchenTickets'] is List) {
        kitchenTickets
          ..clear()
          ..addAll(
            (snap['kitchenTickets'] as List)
                .whereType()
                .map(
                  (e) => KitchenTicket.fromJson(Map<String, dynamic>.from(e)),
                ),
          );
      }
      if (snap['shifts'] is List) {
        final loaded = (snap['shifts'] as List)
            .whereType()
            .map((e) => ShiftSession.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (loaded.isNotEmpty) {
          shifts
            ..clear()
            ..addAll(loaded);
        }
      }
      if (snap['adjustments'] is List) {
        adjustments
          ..clear()
          ..addAll(
            (snap['adjustments'] as List)
                .whereType()
                .map(
                  (e) => StockAdjustment.fromJson(Map<String, dynamic>.from(e)),
                ),
          );
      }
      if (snap['purchaseOrders'] is List) {
        purchaseOrders
          ..clear()
          ..addAll(
            (snap['purchaseOrders'] as List)
                .whereType()
                .map(
                  (e) => PurchaseOrder.fromJson(Map<String, dynamic>.from(e)),
                ),
          );
      }
      if (snap['auditLogs'] is List) {
        auditLogs
          ..clear()
          ..addAll(
            (snap['auditLogs'] as List)
                .whereType()
                .map(
                  (e) => AuditLogEntry.fromJson(Map<String, dynamic>.from(e)),
                ),
          );
      }
      if (snap['integrations'] is Map) {
        final ig = IntegrationSettings.fromJson(
          Map<String, dynamic>.from(snap['integrations'] as Map),
        );
        integrations
          ..mayaEnabled = ig.mayaEnabled
          ..mayaEnvironment = ig.mayaEnvironment
          ..mayaPublicKey = ig.mayaPublicKey
          ..mayaSecretKey = ig.mayaSecretKey
          ..mayaWebhookSecret = ig.mayaWebhookSecret
          ..ecpayEnabled = ig.ecpayEnabled
          ..ecpayMerchantId = ig.ecpayMerchantId
          ..ecpayTerminalId = ig.ecpayTerminalId
          ..ecpaySecretKey = ig.ecpaySecretKey
          ..ecpayCallbackUrl = ig.ecpayCallbackUrl
          ..gcashEnabled = ig.gcashEnabled
          ..gcashAppId = ig.gcashAppId
          ..gcashMerchantId = ig.gcashMerchantId
          ..gcashPublicKey = ig.gcashPublicKey
          ..gcashPrivateKey = ig.gcashPrivateKey;
      }
      if (snap['storageSettings'] is Map) {
        final st = StorageSettings.fromJson(
          Map<String, dynamic>.from(snap['storageSettings'] as Map),
        );
        storageSettings
          ..provider = st.provider
          ..region = st.region
          ..bucket = st.bucket
          ..endpointUrl = st.endpointUrl
          ..accessKeyId = st.accessKeyId
          ..secretAccessKey = st.secretAccessKey
          ..pricePerGbMonthly = st.pricePerGbMonthly
          ..autoArchiveClosedShifts = st.autoArchiveClosedShifts
          ..autoBackupReceipts = st.autoBackupReceipts
          ..localTransactionCount = st.localTransactionCount
          ..lastSyncAt = st.lastSyncAt
          ..lastSyncStatus = st.lastSyncStatus;
      }
      if (snap['paymentRequests'] is List) {
        paymentRequests
          ..clear()
          ..addAll(
            (snap['paymentRequests'] as List)
                .whereType()
                .map(
                  (e) => StoragePaymentRequest.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                ),
          );
      }
      if (snap['generatedLicenses'] is List) {
        generatedLicenses
          ..clear()
          ..addAll(
            (snap['generatedLicenses'] as List)
                .whereType()
                .map(
                  (e) =>
                      GeneratedLicense.fromJson(Map<String, dynamic>.from(e)),
                ),
          );
      }
      if (snap['selectedCustomerId'] != null) {
        final cid = '${snap['selectedCustomerId']}';
        selectedCustomer = customers.where((c) => c.id == cid).firstOrNull;
      } else {
        selectedCustomer = null;
      }
      if (snap['selectedDiscountId'] != null) {
        final did = '${snap['selectedDiscountId']}';
        selectedDiscount = discounts.where((d) => d.id == did).firstOrNull;
      } else {
        selectedDiscount = null;
      }
      if (snap['pointsToRedeem'] is num) {
        pointsToRedeem = (snap['pointsToRedeem'] as num).toInt();
      }
      if (snap['scale'] is Map && _scaleClient != null) {
        final sc = Map<String, dynamic>.from(snap['scale'] as Map);
        _scaleClient!
          ..ip = '${sc['ip'] ?? '192.168.4.1'}'
          ..port = (sc['port'] as num?)?.toInt() ?? 80
          ..enabled = sc['enabled'] != false;
        _scaleClient!.start();
      }
      if (snap['pendingOutbox'] is List) {
        _pendingOutbox
          ..clear()
          ..addAll(
            (snap['pendingOutbox'] as List)
                .whereType()
                .map((e) => Map<String, dynamic>.from(e)),
          );
        pendingOutboxCount = _pendingOutbox.length;
      }
    } catch (_) {
    } finally {
      _restoringSnapshot = false;
      _snapshotLoaded = true;
      super.notifyListeners();
    }
  }

  Future<void> _initFirebase() async {
    if (_firebaseBootError != null) {
      firebaseOnline = false;
      firebaseStatus = 'Offline mode (Firebase init failed)';
      notifyListeners();
      return;
    }
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      firebaseOnline = true;
      firebaseStatus = 'Firebase Firestore · Connected';
      _outboxRetryTimer?.cancel();
      _outboxRetryTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) {
          flushOutbox();
          _replayUnacknowledgedLocalSales();
        },
      );
      notifyListeners();
      await flushOutbox();
      _replayUnacknowledgedLocalSales();
      unawaited(_syncStoreCollectionsFromCloud());
      _syncPurchasingListeners();
    } catch (e) {
      firebaseOnline = false;
      firebaseStatus = 'Firestore unavailable: $e';
      notifyListeners();
    }
  }

  Future<void> flushOutbox() async {
    if (_pendingOutbox.isEmpty) return;
    try {
      final db = FirebaseFirestore.instance;
      final remaining = >[];
      for (final item in _pendingOutbox) {
        try {
          await db
              .collection('${item['collection']}')
              .doc('${item['docId']}')
              .set(
                Map<String, dynamic>.from(item['payload'] as Map),
                SetOptions(merge: true),
              );
          if ('${item['collection']}' == 'sales') {
            final payload = Map<String, dynamic>.from(item['payload'] as Map);
            final saleId = '${payload['id'] ?? item['docId']}';
            final storeId = '${payload['storeId'] ?? activeStoreId}';
            await _markSaleCloudAcknowledged(storeId, saleId);
          }
        } catch (_) {
          remaining.add(item);
        }
      }
      _pendingOutbox
        ..clear()
        ..addAll(remaining);
      pendingOutboxCount = _pendingOutbox.length;
      if (_pendingOutbox.isEmpty) {
        firebaseOnline = true;
        firebaseStatus = 'Firebase Firestore · Synced';
        lastFirebaseSyncAt = DateTime.now();
        storageSettings.lastSyncAt = lastFirebaseSyncAt;
        storageSettings.lastSyncStatus =
            'Connected · Firestore synced (${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')})';
      }
      notifyListeners();
    } catch (e) {
      firebaseOnline = false;
      firebaseStatus = 'Offline queued ($pendingOutboxCount)';
      notifyListeners();
    }
  }

  void _enqueueFirestoreWrite({
    required String collection,
    required String docId,
    required Map<String, dynamic> payload,
  }) {
    final enriched = {
      ...payload,
      'updatedAtIso': DateTime.now().toIso8601String(),
      'updatedBy': currentUser.name,
    };
    _pendingOutbox.removeWhere(
      (e) => e['collection'] == collection && e['docId'] == docId,
    );
    _pendingOutbox.add({
      'collection': collection,
      'docId': docId,
      'payload': enriched,
    });
    pendingOutboxCount = _pendingOutbox.length;
    unawaited(flushOutbox());
  }

  void _syncPurchasing(
    String subcollection,
    String docId,
    Map<String, dynamic> data,
    String action, {
    String? storeIdOverride,
  }) {
    final storeId = storeIdOverride ?? activeStoreId;
    final storeCollection = 'stores/$storeId/$subcollection';
    final rootCollection = switch (subcollection) {
      'sales' => 'sales',
      'orders' => 'orders',
      'purchase_orders' => 'purchase_orders',
      'adjustments' => 'stock_adjustments',
      'products' => 'products',
      _ => subcollection,
    };
    final scopedDocId = '${storeId}_$docId';
    final enriched = {
      ...data,
      'storeId': storeId,
      'eventType': action,
      'syncedFrom': 'ZIRTECH POS',
    };
    _enqueueFirestoreWrite(
      collection: storeCollection,
      docId: docId,
      payload: enriched,
    );
    _enqueueFirestoreWrite(
      collection: rootCollection,
      docId: scopedDocId,
      payload: enriched,
    );
    _enqueueFirestoreWrite(
      collection: 'purchasing_events',
      docId: '${DateTime.now().microsecondsSinceEpoch}_$docId',
      payload: {
        'action': action,
        'entity': subcollection,
        'entityId': docId,
        'storeId': storeId,
        'data': enriched,
      },
    );
  }

  void _syncGlobalRecord(
    String collection,
    String docId,
    Map<String, dynamic> data,
  ) {
    _enqueueFirestoreWrite(
      collection: collection,
      docId: docId,
      payload: {
        ...data,
        'syncedFrom': 'ZIRTECH POS',
      },
    );
  }

  String _productStoreDocId(Product p) => '${p.storeId}_${p.id}';

  void _syncProductRecordToStores(
    Product product,
    String action, {
    Set<String>? extraStoreIds,
  }) {
    final targetStoreIds = <String>{
      product.storeId,
      ...?extraStoreIds,
    };
    final ownerId = activeStoreOwner?.id;
    if (ownerId != null && ownerId.isNotEmpty) {
      for (final st in stores) {
        if (st.ownerAccountId == ownerId) {
          targetStoreIds.add(st.id);
        }
      }
    }
    for (final sid in targetStoreIds) {
      if (sid.isEmpty) continue;
      final copy = product.copyWith(storeId: sid);
      _syncPurchasing(
        'products',
        copy.id,
        copy.toJson(),
        action,
        storeIdOverride: sid,
      );
    }
  }

  Future<void> _deleteProductRecordFromStores(
    Product product, {
    Set<String>? extraStoreIds,
  }) async {
    final targetStoreIds = <String>{
      product.storeId,
      ...?extraStoreIds,
    };
    final ownerId = activeStoreOwner?.id;
    if (ownerId != null && ownerId.isNotEmpty) {
      for (final st in stores) {
        if (st.ownerAccountId == ownerId) {
          targetStoreIds.add(st.id);
        }
      }
    }
    for (final sid in targetStoreIds) {
      if (sid.isEmpty) continue;
      final scopedDocId = '${sid}_${product.id}';
      _pendingOutbox.removeWhere(
        (e) =>
            (e['collection'] == 'stores/$sid/products' &&
                e['docId'] == product.id) ||
            (e['collection'] == 'products' && e['docId'] == scopedDocId),
      );
      try {
        final db = FirebaseFirestore.instance;
        await db
            .collection('stores')
            .doc(sid)
            .collection('products')
            .doc(product.id)
            .delete();
        await db.collection('products').doc(scopedDocId).delete();
      } catch (_) {}
    }
    pendingOutboxCount = _pendingOutbox.length;
  }

  void _scheduleCartSnapshotRestore() {
    _cartSnapshotRestoreTimer?.cancel();
    _cartSnapshotRestoreTimer = Timer(const Duration(seconds: 2), () {
      _restoreMissingCartProductsFromSnapshot();
    });
  }

  Future<void> _restoreMissingCartProductsFromSnapshot() async {
    if (cart.isEmpty && parkedCarts.isEmpty) return;
    final missingById = <String, Product>{};
    for (final item in cart) {
      if (!products.any((p) => p.id == item.product.id)) {
        missingById[item.product.id] = item.product;
      }
    }
    for (final parked in parkedCarts) {
      for (final item in parked.items) {
        if (!products.any((p) => p.id == item.product.id)) {
          missingById[item.product.id] = item.product;
        }
      }
    }
    if (missingById.isEmpty) return;
    for (final p in missingById.values) {
      products.add(p);
      _syncProductRecordToStores(p, 'PRODUCT_RESTORED_FROM_CART');
    }
    notifyListeners();
  }

  Future<void> _syncStoreCollectionsFromCloud() async {
    if (_firebaseBootError != null) return;
    try {
      final db = FirebaseFirestore.instance;
      final storeSnap = await db.collection('stores').get();
      var changed = false;
      for (final doc in storeSnap.docs) {
        final data = doc.data();
        if (data.isEmpty) continue;
        final remote = StoreLocation.fromJson({...data, 'id': doc.id});
        final idx = stores.indexWhere((s) => s.id == remote.id);
        if (idx >= 0) {
          stores[idx] = remote;
        } else {
          stores.add(remote);
        }
        changed = true;
      }
      final ownerSnap = await db.collection('store_owners').get();
      for (final doc in ownerSnap.docs) {
        final data = doc.data();
        if (data.isEmpty) continue;
        final remote = StoreOwnerAccount.fromJson({...data, 'id': doc.id});
        final idx = storeOwnerAccounts.indexWhere((a) => a.id == remote.id);
        if (idx >= 0) {
          storeOwnerAccounts[idx] = remote;
        } else {
          storeOwnerAccounts.add(remote);
        }
        changed = true;
      }
      final staffSnap = await db.collection('staff_users').get();
      for (final doc in staffSnap.docs) {
        final data = doc.data();
        if (data.isEmpty) continue;
        final remote = UserAccount.fromJson({...data, 'id': doc.id});
        final idx = users.indexWhere((u) => u.id == remote.id);
        if (idx >= 0) {
          users[idx] = remote;
        } else {
          users.add(remote);
        }
        changed = true;
      }
      final customerSnap = await db.collection('customers').get();
      for (final doc in customerSnap.docs) {
        final data = doc.data();
        if (data.isEmpty) continue;
        final remote = Customer.fromJson({...data, 'id': doc.id});
        final idx = customers.indexWhere((c) => c.id == remote.id);
        if (idx >= 0) {
          customers[idx] = remote;
        } else {
          customers.add(remote);
        }
        changed = true;
      }
      final shiftSnap = await db.collection('shifts').get();
      for (final doc in shiftSnap.docs) {
        final data = doc.data();
        if (data.isEmpty) continue;
        final remote = ShiftSession.fromJson({...data, 'id': doc.id});
        final idx = shifts.indexWhere((s) => s.id == remote.id);
        if (idx >= 0) {
          shifts[idx] = remote;
        } else {
          shifts.add(remote);
        }
        changed = true;
      }
      if (activeStoreOwner != null) {
        final refreshed = storeOwnerAccounts
            .where((a) => a.id == activeStoreOwner!.id)
            .firstOrNull;
        if (refreshed != null) {
          activeStoreOwner = refreshed;
        }
      }
      if (changed) {
        notifyListeners();
      }
    } catch (_) {}
  }

  void _syncPurchasingListeners() {
    if (_firebaseBootError != null) return;
    if (_syncedStoreId == activeStoreId &&
        _productSyncSubscription != null &&
        _purchaseOrderSyncSubscription != null &&
        _adjustmentSyncSubscription != null &&
        _saleSyncSubscription != null &&
        _kioskOrderSyncSubscription != null &&
        _licenseSyncSubscription != null &&
        _paymentRequestSyncSubscription != null &&
        _storeSyncSubscription != null &&
        _storeOwnerSyncSubscription != null &&
        _staffSyncSubscription != null &&
        _customerSyncSubscription != null &&
        _shiftSyncSubscription != null) {
      return;
    }
    _syncedStoreId = activeStoreId;
    _productSyncSubscription?.cancel();
    _purchaseOrderSyncSubscription?.cancel();
    _adjustmentSyncSubscription?.cancel();
    _saleSyncSubscription?.cancel();
    _kioskOrderSyncSubscription?.cancel();
    _licenseSyncSubscription?.cancel();
    _paymentRequestSyncSubscription?.cancel();
    _storeSyncSubscription?.cancel();
    _storeOwnerSyncSubscription?.cancel();
    _staffSyncSubscription?.cancel();
    _customerSyncSubscription?.cancel();
    _shiftSyncSubscription?.cancel();

    try {
      final db = FirebaseFirestore.instance;
      final storeDoc = db.collection('stores').doc(activeStoreId);

      _productSyncSubscription =
          storeDoc.collection('products').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = Product.fromJson({
            ...data,
            'id': doc.id,
            'storeId': '${data['storeId'] ?? activeStoreId}',
          });
          final idx = products.indexWhere(
            (p) => p.id == remote.id && p.storeId == remote.storeId,
          );
          if (idx >= 0) {
            final local = products[idx];
            final hasPending = _pendingOutbox.any(
              (e) =>
                  (e['collection'] == 'stores/${remote.storeId}/products' &&
                      e['docId'] == remote.id) ||
                  (e['collection'] == 'products' &&
                      e['docId'] == '${remote.storeId}_${remote.id}'),
            );
            if (!hasPending &&
                (local.stock != remote.stock ||
                    local.price != remote.price ||
                    local.cost != remote.cost ||
                    local.name != remote.name ||
                    local.category != remote.category ||
                    local.active != remote.active ||
                    local.lowStockThreshold != remote.lowStockThreshold ||
                    local.imagePath != remote.imagePath)) {
              products[idx] = remote;
              changed = true;
            }
          } else {
            products.add(remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _purchaseOrderSyncSubscription =
          storeDoc.collection('purchase_orders').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = PurchaseOrder.fromJson({...data, 'id': doc.id});
          final idx = purchaseOrders.indexWhere((po) => po.id == remote.id);
          if (idx >= 0) {
            if (purchaseOrders[idx].status != remote.status ||
                purchaseOrders[idx].lines.length != remote.lines.length) {
              purchaseOrders[idx] = remote;
              changed = true;
            }
          } else {
            purchaseOrders.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _adjustmentSyncSubscription =
          storeDoc.collection('adjustments').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = StockAdjustment.fromJson(data);
          final exists = adjustments.any(
            (a) =>
                a.productId == remote.productId &&
                a.timestamp.toIso8601String() ==
                    remote.timestamp.toIso8601String() &&
                a.delta == remote.delta,
          );
          if (!exists) {
            adjustments.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _saleSyncSubscription =
          storeDoc.collection('sales').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = SaleRecord.fromJson({
            ...data,
            'id': doc.id,
            'storeId': '${data['storeId'] ?? activeStoreId}',
          });
          unawaited(_markSaleCloudAcknowledged(remote.storeId, remote.id));
          final idx = sales.indexWhere(
            (s) => s.id == remote.id && s.storeId == remote.storeId,
          );
          if (idx >= 0) {
            final local = sales[idx];
            if (local.refunded != remote.refunded ||
                local.total != remote.total ||
                local.items.length != remote.items.length) {
              sales[idx] = remote;
              changed = true;
            }
          } else {
            sales.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _kioskOrderSyncSubscription =
          storeDoc.collection('kiosk_orders').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final status = '${data['status'] ?? 'Queued'}';
          if (status != 'Queued') {
            final removedCount = parkedCarts.length;
            parkedCarts.removeWhere((p) => p.id == doc.id);
            if (parkedCarts.length != removedCount) {
              changed = true;
            }
            continue;
          }
          final remote = ParkedCart.fromJson({
            ...data,
            'id': doc.id,
            'source': '${data['source'] ?? 'Kiosk'}',
          });
          final idx = parkedCarts.indexWhere((p) => p.id == remote.id);
          if (idx >= 0) {
            if (parkedCarts[idx].items.length != remote.items.length ||
                parkedCarts[idx].label != remote.label) {
              parkedCarts[idx] = remote;
              changed = true;
            }
          } else {
            parkedCarts.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _licenseSyncSubscription =
          db.collection('licenses').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = GeneratedLicense.fromJson({
            ...data,
            'key': '${data['key'] ?? doc.id}',
          });
          final idx = generatedLicenses.indexWhere((l) => l.key == remote.key);
          if (idx >= 0) {
            if (generatedLicenses[idx].assignedStoreId !=
                    remote.assignedStoreId ||
                generatedLicenses[idx].redeemedAt != remote.redeemedAt ||
                generatedLicenses[idx].expiresAt != remote.expiresAt) {
              generatedLicenses[idx] = remote;
              changed = true;
            }
          } else {
            generatedLicenses.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _paymentRequestSyncSubscription =
          db.collection('payment_requests').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = StoragePaymentRequest.fromJson({
            ...data,
            'id': '${data['id'] ?? doc.id}',
          });
          final idx = paymentRequests.indexWhere((r) => r.id == remote.id);
          if (idx >= 0) {
            if (paymentRequests[idx].status != remote.status ||
                paymentRequests[idx].adminNote != remote.adminNote ||
                paymentRequests[idx].reviewedAt != remote.reviewedAt) {
              paymentRequests[idx] = remote;
              changed = true;
            }
          } else {
            paymentRequests.insert(0, remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _storeSyncSubscription =
          db.collection('stores').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = StoreLocation.fromJson({...data, 'id': doc.id});
          final idx = stores.indexWhere((s) => s.id == remote.id);
          if (idx >= 0) {
            final local = stores[idx];
            if (local.name != remote.name ||
                local.address != remote.address ||
                local.storageQuotaMb != remote.storageQuotaMb ||
                local.storageUsedMb != remote.storageUsedMb ||
                local.licenseKey != remote.licenseKey ||
                local.licenseExpiresAt != remote.licenseExpiresAt ||
                local.ownerAccountId != remote.ownerAccountId ||
                local.active != remote.active) {
              stores[idx] = remote;
              changed = true;
            }
          } else {
            stores.add(remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _storeOwnerSyncSubscription =
          db.collection('store_owners').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = StoreOwnerAccount.fromJson({...data, 'id': doc.id});
          final idx = storeOwnerAccounts.indexWhere((a) => a.id == remote.id);
          if (idx >= 0) {
            final local = storeOwnerAccounts[idx];
            if (local.fullName != remote.fullName ||
                local.email != remote.email ||
                local.username != remote.username ||
                local.password != remote.password ||
                local.rfidCardNumber != remote.rfidCardNumber ||
                local.accessRole != remote.accessRole ||
                local.storageQuotaMb != remote.storageQuotaMb ||
                local.storageUsedMb != remote.storageUsedMb ||
                local.active != remote.active) {
              storeOwnerAccounts[idx] = remote;
              changed = true;
            }
          } else {
            storeOwnerAccounts.add(remote);
            changed = true;
          }
        }
        if (activeStoreOwner != null) {
          final refreshed = storeOwnerAccounts
              .where((a) => a.id == activeStoreOwner!.id)
              .firstOrNull;
          if (refreshed != null && refreshed != activeStoreOwner) {
            activeStoreOwner = refreshed;
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _staffSyncSubscription =
          db.collection('staff_users').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = UserAccount.fromJson({...data, 'id': doc.id});
          final idx = users.indexWhere((u) => u.id == remote.id);
          if (idx >= 0) {
            final local = users[idx];
            if (local.name != remote.name ||
                local.pin != remote.pin ||
                local.role != remote.role ||
                local.storeId != remote.storeId ||
                local.active != remote.active ||
                local.permissions.join(',') !=
                    remote.permissions.join(',')) {
              users[idx] = remote;
              changed = true;
            }
          } else {
            users.add(remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _customerSyncSubscription =
          db.collection('customers').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = Customer.fromJson({...data, 'id': doc.id});
          final idx = customers.indexWhere((c) => c.id == remote.id);
          if (idx >= 0) {
            final local = customers[idx];
            if (local.name != remote.name ||
                local.phone != remote.phone ||
                local.email != remote.email ||
                local.tier != remote.tier ||
                local.points != remote.points ||
                local.totalSpent != remote.totalSpent ||
                local.visits != remote.visits) {
              customers[idx] = remote;
              changed = true;
            }
          } else {
            customers.add(remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});

      _shiftSyncSubscription =
          db.collection('shifts').snapshots().listen((snap) {
        var changed = false;
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data.isEmpty) continue;
          final remote = ShiftSession.fromJson({...data, 'id': doc.id});
          final idx = shifts.indexWhere((s) => s.id == remote.id);
          if (idx >= 0) {
            final local = shifts[idx];
            if (local.closedAt != remote.closedAt ||
                local.countedCash != remote.countedCash ||
                local.movements.length != remote.movements.length) {
              shifts[idx] = remote;
              changed = true;
            }
          } else {
            shifts.add(remote);
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }, onError: (_) {});
    } catch (_) {}
  }

  void _syncSnapshotToFirestore() {
    if (_restoringSnapshot || !_snapshotLoaded) return;
    _firestoreSyncDebounce?.cancel();
    _firestoreSyncDebounce = Timer(const Duration(milliseconds: 800), () async {
      if (_firebaseBootError != null) return;
      try {
        final db = FirebaseFirestore.instance;
        await db.collection('pos_snapshots').doc(activeStoreId).set({
          ..._buildLocalSnapshot(),
          'storeId': activeStoreId,
          'syncedAtIso': DateTime.now().toIso8601String(),
          'syncedBy': currentUser.name,
        }, SetOptions(merge: true));
      } catch (_) {}
    });
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (_restoringSnapshot || !_snapshotLoaded) return;
    unawaited(saveLocalSnapshot());
    _syncSnapshotToFirestore();
  }

  void _startAutoLockMonitor() {
    posLockTimer?.cancel();
    posLockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (autoLockMinutes <= 0 || posLocked) return;
      if (DateTime.now().difference(lastInteraction).inMinutes >=
          autoLockMinutes) {
        posLocked = true;
        notifyListeners();
      }
    });
  }

  void registerInteraction() {
    lastInteraction = DateTime.now();
  }

  void lockPos() {
    posLocked = true;
    logAudit('POS_LOCKED', 'Terminal locked by ${currentUser.name}');
    notifyListeners();
  }

  bool unlockWithPin(String pin) {
    final match = users.where((u) => u.active && u.pin == pin).firstOrNull;
    if (match == null) return false;
    currentUser = match;
    if (match.storeId != null &&
        match.storeId!.isNotEmpty &&
        stores.any((s) => s.id == match.storeId && s.active)) {
      activeStoreId = match.storeId!;
    }
    posLocked = false;
    lastInteraction = DateTime.now();
    logAudit('USER_LOGIN', '${match.name} (${match.role.name}) signed in');
    notifyListeners();
    _syncPurchasingListeners();
    unawaited(_loadLocalSales());
    return true;
  }

  bool switchUserByPin(String pin) => unlockWithPin(pin);

  Future<StoreOwnerAccount?> loginStoreOwner({
    required String login,
    required String password,
  }) async {
    final normalized = login.trim().toLowerCase();
    final pass = password.trim();
    if (normalized.isEmpty || pass.isEmpty) return null;
    await _syncStoreCollectionsFromCloud();
    final match = storeOwnerAccounts
        .where((a) =>
            a.active &&
            a.password == pass &&
            (a.username.trim().toLowerCase() == normalized ||
                a.email.trim().toLowerCase() == normalized))
        .firstOrNull;
    if (match == null) return null;
    activeStoreOwner = match;
    final ownerUser =
        users.where((u) => u.role == StaffRole.owner && u.active).firstOrNull;
    if (ownerUser != null) {
      currentUser = ownerUser;
    }
    final ownedStores =
        stores.where((s) => s.ownerAccountId == match.id && s.active).toList();
    if (ownedStores.isNotEmpty) {
      activeStoreId = ownedStores.first.id;
    }
    posLocked = false;
    lastInteraction = DateTime.now();
    logAudit(
      'STORE_OWNER_LOGIN',
      '${match.fullName} (${match.username}) signed in',
    );
    await loadLocalSnapshot();
    await _loadLocalSales();
    notifyListeners();
    _syncPurchasingListeners();
    return match;
  }

  Future<StoreOwnerAccount?> loginStoreOwnerByRfid({
    required String rfidCardNumber,
  }) async {
    final normalized = rfidCardNumber.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    await _syncStoreCollectionsFromCloud();
    final match = storeOwnerAccounts
        .where((a) =>
            a.active &&
            a.rfidCardNumber.trim().isNotEmpty &&
            a.rfidCardNumber.trim().toLowerCase() == normalized)
        .firstOrNull;
    if (match == null) return null;
    activeStoreOwner = match;
    final ownerUser =
        users.where((u) => u.role == StaffRole.owner && u.active).firstOrNull;
    if (ownerUser != null) {
      currentUser = ownerUser;
    }
    final ownedStores =
        stores.where((s) => s.ownerAccountId == match.id && s.active).toList();
    if (ownedStores.isNotEmpty) {
      activeStoreId = ownedStores.first.id;
    }
    posLocked = false;
    lastInteraction = DateTime.now();
    logAudit(
      'STORE_OWNER_RFID_LOGIN',
      '${match.fullName} (${match.username}) signed in via RFID',
    );
    await loadLocalSnapshot();
    await _loadLocalSales();
    notifyListeners();
    _syncPurchasingListeners();
    return match;
  }

  bool loginSuperAdmin({
    required String username,
    required String password,
  }) {
    final u = username.trim().toLowerCase();
    final p = password.trim();
    if (u != 'admin' || p != 'zirtech2026') return false;
    activeStoreOwner = null;
    final adminUser =
        users.where((x) => x.role == StaffRole.admin && x.active).firstOrNull;
    if (adminUser != null) {
      currentUser = adminUser;
    }
    posLocked = false;
    lastInteraction = DateTime.now();
    logAudit('SUPER_ADMIN_LOGIN', 'Super Admin signed in');
    notifyListeners();
    return true;
  }

  Future<void> logoutToRolePortal() async {
    await saveLocalSnapshot();
    activeStoreOwner = null;
    final cashierUser = users.where((u) => u.role == StaffRole.cashier).firstOrNull;
    if (cashierUser != null) {
      currentUser = cashierUser;
    }
    notifyListeners();
  }

  Future<StoreOwnerAccount> registerStoreOwner({
    required String fullName,
    required String address,
    required String email,
    required String username,
    required String password,
    required String storeName,
    required String storeAddress,
    String tin = '000-000-000-000',
    String phone = '+63 900 000 0000',
    String rfidCardNumber = '',
  }) async {
    final owner = StoreOwnerAccount(
      id: 'owner-${DateTime.now().millisecondsSinceEpoch}',
      fullName: fullName.trim(),
      address: address.trim(),
      email: email.trim(),
      username: username.trim(),
      password: password.trim(),
      rfidCardNumber: rfidCardNumber.trim(),
      accessRole: 'Store Owner',
      storageQuotaMb: 50.0,
      storageUsedMb: 0.0,
    );
    storeOwnerAccounts.add(owner);
    final store = StoreLocation(
      id: 'store-${DateTime.now().millisecondsSinceEpoch + 1}',
      name: storeName.trim(),
      address: storeAddress.trim(),
      tin: tin.trim().isEmpty ? '000-000-000-000' : tin.trim(),
      phone: phone.trim().isEmpty ? '+63 900 000 0000' : phone.trim(),
      storageQuotaMb: 50.0,
      storageUsedMb: 0.0,
      ownerAccountId: owner.id,
    );
    stores.add(store);
    activeStoreOwner = owner;
    activeStoreId = store.id;
    final ownerUser =
        users.where((u) => u.role == StaffRole.owner && u.active).firstOrNull;
    if (ownerUser != null) {
      currentUser = ownerUser;
    }
    _syncGlobalRecord('store_owners', owner.id, owner.toJson());
    _syncGlobalRecord('stores', store.id, store.toJson());
    logAudit(
      'STORE_OWNER_REGISTERED',
      'Registered ${owner.fullName} (${owner.username}) with store ${store.name} (50 MB free tier)',
    );
    notifyListeners();
    _syncPurchasingListeners();
    return owner;
  }

  void updateStoreOwnerAccount(StoreOwnerAccount updated) {
    final idx = storeOwnerAccounts.indexWhere((a) => a.id == updated.id);
    if (idx < 0) return;
    storeOwnerAccounts[idx] = updated;
    if (activeStoreOwner?.id == updated.id) {
      activeStoreOwner = updated;
    }
    _syncGlobalRecord('store_owners', updated.id, updated.toJson());
    logAudit(
      'STORE_OWNER_UPDATED',
      'Updated Store Owner ${updated.fullName} (${updated.username})',
    );
    notifyListeners();
  }

  void toggleStoreOwnerActive(String ownerId, bool active) {
    final idx = storeOwnerAccounts.indexWhere((a) => a.id == ownerId);
    if (idx < 0) return;
    storeOwnerAccounts[idx].active = active;
    if (activeStoreOwner?.id == ownerId && !active) {
      activeStoreOwner = null;
    }
    _syncGlobalRecord(
      'store_owners',
      storeOwnerAccounts[idx].id,
      storeOwnerAccounts[idx].toJson(),
    );
    logAudit(
      'STORE_OWNER_STATUS',
      '${storeOwnerAccounts[idx].fullName} set active=$active',
    );
    notifyListeners();
  }

  void deleteStoreOwnerAccount(String ownerId) {
    final idx = storeOwnerAccounts.indexWhere((a) => a.id == ownerId);
    if (idx < 0) return;
    final removed = storeOwnerAccounts.removeAt(idx);
    if (activeStoreOwner?.id == ownerId) {
      activeStoreOwner = null;
    }
    for (final st in stores) {
      if (st.ownerAccountId == ownerId) {
        st.ownerAccountId = null;
        _syncGlobalRecord('stores', st.id, st.toJson());
      }
    }
    _pendingOutbox.removeWhere(
      (e) => e['collection'] == 'store_owners' && e['docId'] == ownerId,
    );
    pendingOutboxCount = _pendingOutbox.length;
    if (_firebaseBootError == null) {
      unawaited(
        FirebaseFirestore.instance
            .collection('store_owners')
            .doc(ownerId)
            .delete()
            .catchError((_) {}),
      );
    }
    logAudit(
      'STORE_OWNER_DELETED',
      'Deleted Store Owner ${removed.fullName} (${removed.username})',
    );
    notifyListeners();
  }

  List<StoreLocation> get visibleStoresForActiveUser {
    if (activeStoreOwner != null) {
      final owned = stores
          .where((s) => s.ownerAccountId == activeStoreOwner!.id)
          .toList();
      if (owned.isNotEmpty) return owned;
    }
    if (currentUser.role == StaffRole.cashier ||
        currentUser.role == StaffRole.manager) {
      final sid = currentUser.storeId;
      if (sid != null && sid.isNotEmpty) {
        final assigned = stores.where((s) => s.id == sid).toList();
        if (assigned.isNotEmpty) return assigned;
      }
    }
    return stores;
  }

  String generateLicenseKey() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final seed = DateTime.now().microsecondsSinceEpoch ^
        (generatedLicenses.length * 7919);
    var state = seed;
    String block() {
      final buf = StringBuffer();
      for (var i = 0; i < 4; i++) {
        state = (state * 1103515245 + 12345) & 0x7fffffff;
        buf.write(chars[state % chars.length]);
      }
      return buf.toString();
    }

    return 'ZPOS-${block()}-${block()}-${block()}';
  }

  GeneratedLicense createGeneratedLicense({
    required String planName,
    required int durationDays,
    String? customKey,
  }) {
    final key = (customKey == null || customKey.trim().isEmpty)
        ? generateLicenseKey()
        : customKey.trim().toUpperCase();
    final lic = GeneratedLicense(
      key: key,
      planName: planName,
      durationDays: durationDays,
      createdAt: DateTime.now(),
    );
    generatedLicenses.insert(0, lic);
    _syncGlobalRecord('licenses', lic.key, lic.toJson());
    logAudit(
      'LICENSE_GENERATED',
      'Generated $planName ($durationDays days) key $key',
    );
    notifyListeners();
    return lic;
  }

  bool redeemStoreLicenseKey(String rawKey) {
    final key = rawKey.trim().toUpperCase();
    if (key.isEmpty) return false;
    final idx = generatedLicenses.indexWhere((l) => l.key == key);
    if (idx < 0) return false;
    final lic = generatedLicenses[idx];
    if (lic.isRedeemed && lic.assignedStoreId != activeStoreId) {
      return false;
    }
    final now = DateTime.now();
    final base = (activeStore.licenseExpiresAt != null &&
            activeStore.licenseExpiresAt!.isAfter(now))
        ? activeStore.licenseExpiresAt!
        : now;
    final expiry = base.add(Duration(days: lic.durationDays));
    lic.assignedStoreId = activeStore.id;
    lic.assignedStoreName = activeStore.name;
    lic.redeemedAt = now;
    lic.expiresAt = expiry;
    activeStore.licenseKey = lic.key;
    activeStore.licenseExpiresAt = expiry;
    _syncGlobalRecord('licenses', lic.key, lic.toJson());
    _syncGlobalRecord('stores', activeStore.id, activeStore.toJson());
    logAudit(
      'LICENSE_ACTIVATED',
      'Activated ${lic.planName} ($key) on ${activeStore.name} until ${expiry.toIso8601String().split('T').first}',
    );
    notifyListeners();
    return true;
  }

  void logAudit(String action, String detail) {
    auditLogs.insert(
      0,
      AuditLogEntry(
        timestamp: DateTime.now(),
        user: currentUser.name,
        action: action,
        detail: detail,
      ),
    );
    if (auditLogs.length > 250) auditLogs.removeLast();
  }

  StoreLocation get activeStore =>
      stores.firstWhere((s) => s.id == activeStoreId, orElse: () => stores.first);

  StoreOwnerAccount? get activeOwnerForCurrentStore {
    if (activeStoreOwner != null) return activeStoreOwner;
    final ownerId = activeStore.ownerAccountId;
    if (ownerId == null || ownerId.isEmpty) return null;
    return storeOwnerAccounts.where((a) => a.id == ownerId).firstOrNull;
  }

  double get activeStorageQuotaMb =>
      activeOwnerForCurrentStore?.storageQuotaMb ?? activeStore.storageQuotaMb;

  double get activeStorageUsedMb =>
      activeOwnerForCurrentStore?.storageUsedMb ?? activeStore.storageUsedMb;

  double get storageRemainingMb =>
      (activeStorageQuotaMb - activeStorageUsedMb).clamp(0, double.infinity);

  bool get storageFull => storageRemainingMb <= 0.001;

  bool canStoreBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return (activeStorageUsedMb + mb) <= activeStorageQuotaMb + 0.0001;
  }

  void _recordStorageBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    final owner = activeOwnerForCurrentStore;
    if (owner != null) {
      owner.storageUsedMb = (owner.storageUsedMb + mb).clamp(0, 999999);
      activeStore.storageUsedMb = owner.storageUsedMb;
      _syncGlobalRecord('store_owners', owner.id, owner.toJson());
    } else {
      activeStore.storageUsedMb =
          (activeStore.storageUsedMb + mb).clamp(0, 999999);
    }
    _syncGlobalRecord('stores', activeStore.id, activeStore.toJson());
  }

  void resetStoreStorageUsage(String storeId) {
    final idx = stores.indexWhere((s) => s.id == storeId);
    if (idx < 0) return;
    stores[idx].storageUsedMb = 0;
    final ownerId = stores[idx].ownerAccountId;
    if (ownerId != null && ownerId.isNotEmpty) {
      final ownerIdx = storeOwnerAccounts.indexWhere((a) => a.id == ownerId);
      if (ownerIdx >= 0) {
        storeOwnerAccounts[ownerIdx].storageUsedMb = 0;
        _syncGlobalRecord(
          'store_owners',
          storeOwnerAccounts[ownerIdx].id,
          storeOwnerAccounts[ownerIdx].toJson(),
        );
      }
    }
    _syncGlobalRecord('stores', stores[idx].id, stores[idx].toJson());
    logAudit(
      'STORAGE_RESET',
      'Reset used storage counter for ${stores[idx].name}',
    );
    notifyListeners();
  }

  void setActiveStore(String id) {
    if (activeStoreId == id) return;
    activeStoreId = id;
    if (!shifts.any((s) => s.storeId == id && s.isOpen)) {
      shifts.insert(
        0,
        ShiftSession(
          id: 'SH-${100 + shifts.length + 1}',
          storeId: id,
          openedBy: currentUser.name,
          openedAt: DateTime.now(),
          openingFloat: 3000.0,
        ),
      );
    }
    logAudit('STORE_SWITCHED', 'Switched active branch to ${activeStore.name}');
    notifyListeners();
    _syncPurchasingListeners();
    unawaited(_loadLocalSales());
  }

  void addStoreLocation(StoreLocation store) {
    if (store.ownerAccountId == null && activeStoreOwner != null) {
      store.ownerAccountId = activeStoreOwner!.id;
    }
    stores.add(store);
    _syncGlobalRecord('stores', store.id, store.toJson());
    logAudit('STORE_ADDED', 'Added branch ${store.name}');
    notifyListeners();
  }

  void updateStoreLocation(StoreLocation updated) {
    final idx = stores.indexWhere((s) => s.id == updated.id);
    if (idx < 0) return;
    stores[idx] = updated;
    _syncGlobalRecord('stores', updated.id, updated.toJson());
    logAudit('STORE_UPDATED', 'Updated branch ${updated.name}');
    notifyListeners();
  }

  void deleteStoreLocation(String storeId) {
    if (stores.length <= 1) return;
    final idx = stores.indexWhere((s) => s.id == storeId);
    if (idx < 0) return;
    final removed = stores.removeAt(idx);
    if (activeStoreId == storeId) {
      activeStoreId = stores.first.id;
    }
    _pendingOutbox.removeWhere(
      (e) => e['collection'] == 'stores' && e['docId'] == storeId,
    );
    pendingOutboxCount = _pendingOutbox.length;
    if (_firebaseBootError == null) {
      unawaited(
        FirebaseFirestore.instance
            .collection('stores')
            .doc(storeId)
            .delete()
            .catchError((_) {}),
      );
    }
    logAudit('STORE_DELETED', 'Deleted branch ${removed.name}');
    notifyListeners();
  }

  void addStaffUser(UserAccount user) {
    if ((user.role == StaffRole.cashier || user.role == StaffRole.manager) &&
        (user.storeId == null || user.storeId!.isEmpty)) {
      user.storeId = activeStoreId;
    }
    users.add(user);
    _syncGlobalRecord('staff_users', user.id, user.toJson());
    logAudit('STAFF_ADDED', 'Added staff ${user.name} (${user.role.name})');
    notifyListeners();
  }

  void toggleStaffActive(String userId, bool active) {
    final idx = users.indexWhere((u) => u.id == userId);
    if (idx < 0 || users[idx].id == currentUser.id) return;
    users[idx].active = active;
    _syncGlobalRecord('staff_users', users[idx].id, users[idx].toJson());
    logAudit('STAFF_STATUS', '${users[idx].name} active=$active');
    notifyListeners();
  }

  void updateStaffUser(UserAccount updated) {
    final idx = users.indexWhere((u) => u.id == updated.id);
    if (idx < 0) return;
    users[idx] = updated;
    if (currentUser.id == updated.id) {
      currentUser = updated;
    }
    _syncGlobalRecord('staff_users', updated.id, updated.toJson());
    logAudit(
      'STAFF_UPDATED',
      'Updated staff ${updated.name} (${updated.role.name})',
    );
    notifyListeners();
  }

  void deleteStaffUser(String userId) {
    final idx = users.indexWhere((u) => u.id == userId);
    if (idx < 0 || users[idx].id == currentUser.id) return;
    final removed = users.removeAt(idx);
    _pendingOutbox.removeWhere(
      (e) => e['collection'] == 'staff_users' && e['docId'] == userId,
    );
    pendingOutboxCount = _pendingOutbox.length;
    if (_firebaseBootError == null) {
      unawaited(
        FirebaseFirestore.instance
            .collection('staff_users')
            .doc(userId)
            .delete()
            .catchError((_) {}),
      );
    }
    logAudit('STAFF_DELETED', 'Deleted staff ${removed.name}');
    notifyListeners();
  }

  void addDiscountRule(DiscountRule rule) {
    discounts.add(rule);
    logAudit('DISCOUNT_ADDED', 'Added promo ${rule.name}');
    notifyListeners();
  }

  void toggleDiscountRule(String id, bool active) {
    final idx = discounts.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    discounts[idx].active = active;
    notifyListeners();
  }

  void addPrinterDevice(PrinterDevice printer) {
    printers.add(printer);
    logAudit('PRINTER_ADDED', 'Added printer ${printer.name}');
    notifyListeners();
  }

  void togglePrinterDevice(String id, bool enabled) {
    final idx = printers.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    printers[idx].enabled = enabled;
    notifyListeners();
  }

  void updateIntegrations(void Function(IntegrationSettings s) update) {
    update(integrations);
    logAudit(
      'INTEGRATIONS_SAVED',
      'Updated Maya / ECPay / GCash API credentials',
    );
    notifyListeners();
  }

  void updateStorageSettings(void Function(StorageSettings s) update) {
    update(storageSettings);
    storageSettings.lastSyncAt = DateTime.now();
    storageSettings.lastSyncStatus =
        'Connected · Saved (${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')})';
    logAudit(
      'STORAGE_SAVED',
      'Updated cloud storage (${storageSettings.provider} · ${storageSettings.bucket})',
    );
    notifyListeners();
  }

  void submitStoragePaymentRequest({
    required double requestedGb,
    required String paymentMethod,
    required String referenceCode,
    String? receiptImagePath,
    String? receiptImageBase64,
  }) {
    final owner = activeOwnerForCurrentStore;
    final req = StoragePaymentRequest(
      id: 'PAY-${DateTime.now().millisecondsSinceEpoch}',
      storeId: activeStore.id,
      storeName: activeStore.name,
      ownerName: owner?.fullName ?? currentUser.name,
      ownerEmail: owner?.email ?? '',
      referenceCode: referenceCode.trim(),
      requestedGb: requestedGb,
      amount: requestedGb * storageSettings.pricePerGbMonthly,
      paymentMethod: paymentMethod,
      receiptImagePath: receiptImagePath,
      receiptImageBase64: receiptImageBase64,
      submittedAt: DateTime.now(),
    );
    paymentRequests.insert(0, req);
    _syncGlobalRecord('payment_requests', req.id, req.toJson());
    logAudit(
      'PAYMENT_SUBMITTED',
      '${activeStore.name} submitted $currencySymbol${req.amount.toStringAsFixed(2)} for +${requestedGb.toStringAsFixed(1)} GB ($paymentMethod)',
    );
    notifyListeners();
  }

  void approvePayment(String requestId, {String? note}) {
    final idx = paymentRequests.indexWhere((r) => r.id == requestId);
    if (idx < 0) return;
    final req = paymentRequests[idx];
    if (req.status == 'Approved') return;
    req.status = 'Approved';
    req.adminNote = note;
    req.reviewedAt = DateTime.now();
    final addedMb = req.requestedGb * 1024.0;
    final storeIdx = stores.indexWhere((s) => s.id == req.storeId);
    if (storeIdx >= 0) {
      stores[storeIdx].storageQuotaMb += addedMb;
      final ownerId = stores[storeIdx].ownerAccountId;
      if (ownerId != null && ownerId.isNotEmpty) {
        final ownerIdx = storeOwnerAccounts.indexWhere((a) => a.id == ownerId);
        if (ownerIdx >= 0) {
          storeOwnerAccounts[ownerIdx].storageQuotaMb += addedMb;
          stores[storeIdx].storageQuotaMb =
              storeOwnerAccounts[ownerIdx].storageQuotaMb;
          _syncGlobalRecord(
            'store_owners',
            storeOwnerAccounts[ownerIdx].id,
            storeOwnerAccounts[ownerIdx].toJson(),
          );
        }
      }
      _syncGlobalRecord(
        'stores',
        stores[storeIdx].id,
        stores[storeIdx].toJson(),
      );
    }
    _syncGlobalRecord('payment_requests', req.id, req.toJson());
    logAudit(
      'PAYMENT_APPROVED',
      'Approved ${req.id} (+${req.requestedGb.toStringAsFixed(1)} GB / +${addedMb.toStringAsFixed(0)} MB) for ${req.storeName}',
    );
    notifyListeners();
  }

  void rejectPayment(String requestId, {String? note}) {
    final idx = paymentRequests.indexWhere((r) => r.id == requestId);
    if (idx < 0) return;
    final req = paymentRequests[idx];
    req.status = 'Rejected';
    req.adminNote = note;
    req.reviewedAt = DateTime.now();
    _syncGlobalRecord('payment_requests', req.id, req.toJson());
    logAudit('PAYMENT_REJECTED', 'Rejected ${req.id} for ${req.storeName}');
    notifyListeners();
  }

  double get scaleLiveWeightKg => bluetoothScale.connected
      ? bluetoothScale.liveWeightKg
      : (_scaleClient?.liveWeightKg ?? 0.0);
  bool get scaleStable => bluetoothScale.connected
      ? bluetoothScale.stable
      : (_scaleClient?.stable ?? false);
  bool get scaleConnected =>
      bluetoothScale.connected || (_scaleClient?.connected ?? false);
  String get scaleStatus => bluetoothScale.connected
      ? bluetoothScale.statusMessage
      : (_scaleClient?.statusMessage ?? 'Offline');
  String get scaleIp => _scaleClient?.ip ?? '192.168.4.1';
  int get scalePort => _scaleClient?.port ?? 80;
  bool get scaleEnabled => _scaleClient?.enabled ?? false;

  void updateScaleConfig({
    required String ip,
    required int port,
    required bool enabled,
  }) {
    _scaleClient
      ?..ip = ip
      ..port = port
      ..enabled = enabled;
    _scaleClient?.start();
    notifyListeners();
  }

  Future<bool> tareScale() async {
    if (bluetoothScale.connected) {
      return bluetoothScale.tare();
    }
    return (_scaleClient?.sendCommand('tare')) ?? Future.value(false);
  }

  Future<bool> zeroScale() async {
    if (bluetoothScale.connected) {
      return bluetoothScale.zero();
    }
    return (_scaleClient?.sendCommand('zero')) ?? Future.value(false);
  }

  ShiftSession? get currentShift =>
      shifts.where((s) => s.storeId == activeStoreId && s.isOpen).firstOrNull;

  void openShift(double openingFloat) {
    if (currentShift != null) return;
    final shift = ShiftSession(
      id: 'SH-${100 + shifts.length + 1}',
      storeId: activeStoreId,
      openedBy: currentUser.name,
      openedAt: DateTime.now(),
      openingFloat: openingFloat,
    );
    shifts.insert(0, shift);
    _syncGlobalRecord('shifts', shift.id, shift.toJson());
    logAudit('SHIFT_OPENED', 'Opened shift with float ${fmt(openingFloat)}');
    notifyListeners();
  }

  void addCashMovement(String type, double amount, String reason) {
    final shift = currentShift;
    if (shift == null || amount <= 0) return;
    shift.movements.add(
      CashDrawerMovement(
        timestamp: DateTime.now(),
        type: type,
        amount: amount,
        reason: reason,
        user: currentUser.name,
      ),
    );
    _syncGlobalRecord('shifts', shift.id, shift.toJson());
    logAudit('DRAWER_$type', '${fmt(amount)} · $reason');
    notifyListeners();
  }

  double get currentShiftCashSales {
    final shift = currentShift;
    if (shift == null) return 0;
    return sales
        .where(
          (s) =>
              s.storeId == activeStoreId &&
              !s.refunded &&
              s.timestamp.isAfter(shift.openedAt),
        )
        .fold(0.0, (sum, s) {
      final cashPaid = s.payments
          .where((p) => p.method == 'Cash')
          .fold(0.0, (a, b) => a + b.amount);
      return sum + (cashPaid - s.changeDue).clamp(0, double.infinity);
    });
  }

  double get expectedDrawerCash {
    final shift = currentShift;
    if (shift == null) return 0;
    return shift.openingFloat + currentShiftCashSales + shift.netMovements;
  }

  void closeShift(double countedCash) {
    final shift = currentShift;
    if (shift == null) return;
    shift.closedAt = DateTime.now();
    shift.closedBy = currentUser.name;
    shift.countedCash = countedCash;
    _syncGlobalRecord('shifts', shift.id, shift.toJson());
    logAudit(
      'SHIFT_CLOSED',
      'Closed ${shift.id}. Expected ${fmt(expectedDrawerCash)}, Counted ${fmt(countedCash)}',
    );
    notifyListeners();
  }

  List<String> get categories {
    final set = <String>{'All'};
    for (final p in storeProducts) {
      if (p.active) set.add(p.category);
    }
    return set.toList();
  }

  List<Product> get storeProducts {
    final direct = products.where((p) => p.storeId == activeStoreId).toList();
    if (direct.isNotEmpty) return direct;
    final ownerId = activeOwnerForCurrentStore?.id;
    if (ownerId != null && ownerId.isNotEmpty) {
      final siblingIds = stores
          .where((s) => s.ownerAccountId == ownerId)
          .map((s) => s.id)
          .toSet();
      return products.where((p) => siblingIds.contains(p.storeId)).toList();
    }
    return direct;
  }

  List<Product> get filteredProducts {
    final q = searchQuery.trim().toLowerCase();
    return storeProducts.where((p) {
      if (!p.active) return false;
      if (showFavoritesOnly && !favoriteProductIds.contains(p.id)) {
        return false;
      }
      if (selectedCategory != 'All' && p.category != selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.barcode.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();
  }

  void toggleFavorite(String productId) {
    if (!favoriteProductIds.remove(productId)) {
      favoriteProductIds.add(productId);
    }
    notifyListeners();
  }

  void setCategory(String category) {
    selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    searchQuery = query;
    notifyListeners();
  }

  void setOrderType(String type) {
    activeOrderType = type;
    notifyListeners();
  }

  void addToCart(
    Product product, {
    ProductVariant? variant,
    List<ModifierOption> selectedModifiers = const [],
    double quantity = 1,
    String note = '',
  }) {
    final candidate = CartItem(
      product: product,
      variant: variant,
      selectedModifiers: selectedModifiers,
      quantity: quantity,
      note: note,
    );
    final idx = cart.indexWhere((c) => c.lineKey == candidate.lineKey);
    if (idx >= 0) {
      cart[idx] = cart[idx].copyWith(quantity: cart[idx].quantity + quantity);
    } else {
      cart.add(candidate);
    }
    registerInteraction();
    notifyListeners();
  }

  bool scanBarcode(String code) {
    final cleaned = code.trim();
    if (cleaned.isEmpty) return false;
    for (final p in storeProducts) {
      if (!p.active) continue;
      if (p.barcode == cleaned ||
          p.sku.toLowerCase() == cleaned.toLowerCase()) {
        addToCart(p);
        return true;
      }
      for (final v in p.variants) {
        if (v.barcode == cleaned ||
            v.sku.toLowerCase() == cleaned.toLowerCase()) {
          addToCart(p, variant: v);
          return true;
        }
      }
    }
    return false;
  }

  void updateCartLine(
    int index, {
    double? quantity,
    String? note,
    double? itemDiscount,
  }) {
    if (index < 0 || index >= cart.length) return;
    if (quantity != null && quantity <= 0) {
      cart.removeAt(index);
    } else {
      cart[index] = cart[index].copyWith(
        quantity: quantity,
        note: note,
        itemDiscount: itemDiscount,
      );
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    selectedDiscount = null;
    pointsToRedeem = 0;
    notifyListeners();
  }

  void parkCurrentCart(String label) {
    if (cart.isEmpty) return;
    parkedCarts.insert(
      0,
      ParkedCart(
        id: 'PK-${DateTime.now().millisecondsSinceEpoch % 100000}',
        label: label.trim().isEmpty ? tableOrBuzzer : label.trim(),
        orderType: activeOrderType,
        customer: selectedCustomer,
        items: List<CartItem>.from(cart),
        savedAt: DateTime.now(),
      ),
    );
    clearCart();
    logAudit('ORDER_PARKED', 'Parked ticket "$label"');
  }

  Future<ParkedCart> createKioskOrder({
    required String guestName,
    required String orderType,
    String orderNote = '',
  }) async {
    final ticketNumber = 'KSK-${DateTime.now().millisecondsSinceEpoch % 10000}';
    final label = guestName.trim().isEmpty
        ? '$ticketNumber · Self-Service'
        : '${guestName.trim()} ($ticketNumber)';
    final parked = ParkedCart(
      id: ticketNumber,
      label: label,
      orderType: orderType,
      customer: selectedCustomer,
      items: List<CartItem>.from(cart),
      savedAt: DateTime.now(),
      source: 'Kiosk',
      orderNote: orderNote.trim().isEmpty ? null : orderNote.trim(),
    );
    parkedCarts.insert(0, parked);
    clearCart();
    _syncPurchasing(
      'kiosk_orders',
      parked.id,
      {
        ...parked.toJson(),
        'status': 'Queued',
      },
      'KIOSK_ORDER_SUBMITTED',
    );
    logAudit(
      'KIOSK_ORDER_SUBMITTED',
      'Kiosk order ${parked.id} (${parked.label}) · ${fmt(parked.total)}',
    );
    notifyListeners();
    return parked;
  }

  void restoreParkedCart(ParkedCart parked) {
    cart
      ..clear()
      ..addAll(parked.items);
    activeOrderType = parked.orderType;
    tableOrBuzzer = parked.label;
    selectedCustomer = parked.customer;
    parkedCarts.removeWhere((p) => p.id == parked.id);
    if (parked.source == 'Kiosk') {
      _syncPurchasing(
        'kiosk_orders',
        parked.id,
        {
          ...parked.toJson(),
          'status': 'Claimed',
        },
        'KIOSK_ORDER_CLAIMED',
      );
    }
    notifyListeners();
  }

  void selectCustomer(Customer? customer) {
    selectedCustomer = customer;
    pointsToRedeem = 0;
    notifyListeners();
  }

  void addCustomer(Customer customer) {
    customers.insert(0, customer);
    selectedCustomer = customer;
    _syncGlobalRecord('customers', customer.id, customer.toJson());
    logAudit('CUSTOMER_ADDED', 'Added customer ${customer.name}');
    notifyListeners();
  }

  void setDiscount(DiscountRule? rule) {
    selectedDiscount = rule;
    notifyListeners();
  }

  bool applyPromoCode(String code) {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return false;
    final match = discounts
        .where(
          (d) =>
              d.active &&
              d.promoCode != null &&
              d.promoCode!.toUpperCase() == normalized &&
              cartSubtotal >= d.minSubtotal,
        )
        .firstOrNull;
    if (match == null) return false;
    selectedDiscount = match;
    notifyListeners();
    return true;
  }

  void setPointsToRedeem(int points) {
    final maxPoints = selectedCustomer?.points ?? 0;
    pointsToRedeem = points.clamp(0, maxPoints);
    notifyListeners();
  }

  double get cartSubtotal => cart.fold(0.0, (s, i) => s + i.lineSubtotal);

  double get cartDiscountAmount {
    final d = selectedDiscount;
    if (d == null || cartSubtotal < d.minSubtotal) return 0;
    final raw = d.isPercent ? cartSubtotal * (d.value / 100.0) : d.value;
    return raw.clamp(0, cartSubtotal);
  }

  double get pointsDiscountValue {
    final maxAllowed =
        (cartSubtotal - cartDiscountAmount).clamp(0, double.infinity);
    return (pointsToRedeem * pointRedemptionValue).clamp(0, maxAllowed);
  }

  double get discountedSubtotal =>
      (cartSubtotal - cartDiscountAmount - pointsDiscountValue)
          .clamp(0, double.infinity);

  double get cartServiceCharge =>
      serviceChargeEnabled ? discountedSubtotal * serviceChargeRate : 0;

  double get cartTax {
    if (!taxEnabled || discountedSubtotal <= 0) return 0;
    if (taxInclusive) {
      return discountedSubtotal - (discountedSubtotal / (1 + taxRate));
    }
    return discountedSubtotal * taxRate;
  }

  double get cartTotal =>
      discountedSubtotal +
      cartServiceCharge +
      (taxInclusive ? 0 : cartTax);

  int get cartItemCount => cart.fold(0, (s, i) => s + i.quantity.ceil());

  Future<SaleRecord?> completeSale(List<PaymentSplit> payments) async {
    if (cart.isEmpty) return null;
    if (storageFull) {
      logAudit(
        'STORAGE_QUOTA_BLOCKED',
        'Blocked sale: ${activeStore.name} reached ${activeStorageQuotaMb.toStringAsFixed(0)} MB limit',
      );
      return null;
    }

    final totalDue = cartTotal;
    final totalPaid = payments.fold(0.0, (s, p) => s + p.amount);
    final changeDue = (totalPaid - totalDue).clamp(0.0, double.infinity);

    final itemsCopy = cart
        .map(
          (c) => CartItem(
            product: c.product,
            variant: c.variant,
            selectedModifiers: List<ModifierOption>.from(c.selectedModifiers),
            quantity: c.quantity,
            note: c.note,
            itemDiscount: c.itemDiscount,
          ),
        )
        .toList();

    for (final item in itemsCopy) {
      _deductStockForItem(item);
    }

    final totalCost = itemsCopy.fold(0.0, (s, i) => s + i.lineCost);
    final receiptId = 'ZR-${nextReceiptNumber++}';

    if (selectedCustomer != null) {
      selectedCustomer!.points -= pointsToRedeem;
      final earned = (totalDue * pointsPerCurrency).floor();
      selectedCustomer!.points += earned;
      selectedCustomer!.totalSpent += totalDue;
      selectedCustomer!.visits += 1;
      _syncGlobalRecord(
        'customers',
        selectedCustomer!.id,
        selectedCustomer!.toJson(),
      );
    }

    final sale = SaleRecord(
      id: receiptId,
      storeId: activeStoreId,
      timestamp: DateTime.now(),
      cashierName: currentUser.name,
      orderType: activeOrderType,
      tableOrBuzzer: tableOrBuzzer,
      customer: selectedCustomer,
      items: itemsCopy,
      subtotal: cartSubtotal,
      discountAmount: cartDiscountAmount,
      pointsRedeemedValue: pointsDiscountValue,
      taxAmount: cartTax,
      serviceCharge: cartServiceCharge,
      total: totalDue,
      totalCost: totalCost,
      payments: payments,
      amountTendered: totalPaid,
      changeDue: changeDue,
    );

    final persisted = await persistSale(sale);
    if (!persisted) {
      logAudit(
        'STORAGE_QUOTA_BLOCKED',
        'Blocked sale $receiptId: insufficient remaining storage quota',
      );
      return null;
    }

    sales.insert(0, sale);
    _recentLocalSaleIds.add(sale.id);
    if (_recentLocalSaleIds.length > 100) {
      _recentLocalSaleIds.remove(_recentLocalSaleIds.first);
    }
    _scheduleCartSnapshotRestore();

    if (itemsCopy.any((i) => i.product.kitchenStation != 'Counter')) {
      kitchenTickets.insert(
        0,
        KitchenTicket(
          id: 'KDS-${receiptId.split('-').last}',
          saleId: receiptId,
          orderType: activeOrderType,
          label: tableOrBuzzer,
          createdAt: DateTime.now(),
          items: itemsCopy,
        ),
      );
    }

    logAudit(
      'SALE_COMPLETED',
      '$receiptId · ${fmt(totalDue)} (${sale.primaryPaymentMethod})',
    );
    clearCart();
    return sale;
  }

  void _deductStockForItem(CartItem item) {
    final prodIndex = products.indexWhere(
      (p) => p.id == item.product.id && p.storeId == activeStoreId,
    );
    if (prodIndex < 0) return;
    final prod = products[prodIndex];
    if (prod.isComposite) {
      for (final comp in prod.recipe) {
        final cIdx = products.indexWhere(
          (p) => p.id == comp.productId && p.storeId == activeStoreId,
        );
        if (cIdx >= 0 && products[cIdx].trackStock) {
          final delta = (comp.qtyPerUnit * item.quantity).ceil();
          products[cIdx].stock = (products[cIdx].stock - delta).clamp(0, 999999);
          _syncProductRecordToStores(products[cIdx], 'STOCK_DEDUCTED');
        }
      }
      return;
    }
    if (!prod.trackStock) return;
    final qty = item.quantity.ceil();
    if (item.variant != null) {
      final vIdx = prod.variants.indexWhere((v) => v.id == item.variant!.id);
      if (vIdx >= 0) {
        prod.variants[vIdx].stock =
            (prod.variants[vIdx].stock - qty).clamp(0, 999999);
      }
    }
    prod.stock = (prod.stock - qty).clamp(0, 999999);
    _syncProductRecordToStores(prod, 'STOCK_DEDUCTED');
  }

  void refundSale(SaleRecord sale, String reason) {
    if (sale.refunded) return;
    sale.refunded = true;
    sale.refundReason = reason;
    sale.refundedAt = DateTime.now();
    for (final item in sale.items) {
      final prodIndex = products.indexWhere(
        (p) => p.id == item.product.id && p.storeId == activeStoreId,
      );
      if (prodIndex >= 0 && products[prodIndex].trackStock) {
        products[prodIndex].stock += item.quantity.ceil();
        _syncProductRecordToStores(products[prodIndex], 'STOCK_REFUNDED');
      }
    }
    _syncPurchasing('sales', sale.id, sale.toJson(), 'SALE_REFUNDED');
    logAudit('SALE_REFUNDED', '${sale.id} refunded · $reason');
    notifyListeners();
  }

  void advanceKitchenTicket(String ticketId) {
    final idx = kitchenTickets.indexWhere((k) => k.id == ticketId);
    if (idx < 0) return;
    final current = kitchenTickets[idx].status;
    kitchenTickets[idx].status = switch (current) {
      'Queued' => 'Preparing',
      'Preparing' => 'Ready',
      _ => 'Served',
    };
    notifyListeners();
  }

  void addProduct(Product product) {
    final scoped = product.storeId.isEmpty
        ? product.copyWith(storeId: activeStoreId)
        : product;
    products.insert(0, scoped);
    _syncProductRecordToStores(scoped, 'PRODUCT_CREATED');
    logAudit('PRODUCT_CREATED', '${scoped.name} (${scoped.sku})');
    notifyListeners();
  }

  void updateProduct(Product updated) {
    final idx = products.indexWhere((p) => p.id == updated.id);
    if (idx < 0) return;
    final previousStoreId = products[idx].storeId;
    final preservedStoreId =
        updated.storeId.isEmpty ? previousStoreId : updated.storeId;
    final finalProduct = updated.copyWith(storeId: preservedStoreId);
    products[idx] = finalProduct;
    _syncProductRecordToStores(
      finalProduct,
      'PRODUCT_UPDATED',
      extraStoreIds: {previousStoreId},
    );
    logAudit('PRODUCT_UPDATED', '${finalProduct.name} (${finalProduct.sku})');
    notifyListeners();
  }

  void deleteProduct(String productId) {
    final idx = products.indexWhere((p) => p.id == productId);
    if (idx < 0) return;
    final removed = products[idx];
    products.removeWhere((p) => p.id == productId);
    favoriteProductIds.remove(productId);
    unawaited(
      _deleteProductRecordFromStores(
        removed,
        extraStoreIds: {activeStoreId},
      ),
    );
    logAudit('PRODUCT_DELETED', '${removed.name} (${removed.sku})');
    notifyListeners();
  }

  void adjustStock(String productId, int delta, String reason) {
    final idx = products.indexWhere(
      (p) => p.id == productId && p.storeId == activeStoreId,
    );
    if (idx < 0) return;
    products[idx].stock = (products[idx].stock + delta).clamp(0, 999999);
    final adj = StockAdjustment(
      timestamp: DateTime.now(),
      productId: productId,
      productName: products[idx].name,
      delta: delta,
      reason: reason,
      user: currentUser.name,
    );
    adjustments.insert(0, adj);
    _syncProductRecordToStores(products[idx], 'STOCK_ADJUSTED');
    _syncPurchasing(
      'adjustments',
      '${adj.timestamp.microsecondsSinceEpoch}',
      adj.toJson(),
      'STOCK_ADJUSTED',
    );
    logAudit(
      'STOCK_ADJUST',
      '${products[idx].name} ${delta >= 0 ? '+$delta' : '$delta'} ($reason)',
    );
    notifyListeners();
  }

  void createPurchaseOrder(
    Supplier supplier,
    List<PurchaseOrderLine> lines,
  ) {
    final po = PurchaseOrder(
      id: 'PO-${DateTime.now().millisecondsSinceEpoch % 100000}',
      supplierId: supplier.id,
      supplierName: supplier.name,
      createdAt: DateTime.now(),
      lines: lines,
    );
    purchaseOrders.insert(0, po);
    _syncPurchasing('purchase_orders', po.id, po.toJson(), 'PO_CREATED');
    logAudit('PO_CREATED', '${po.id} to ${supplier.name}');
    notifyListeners();
  }

  void receivePurchaseOrder(String poId, Map<String, int> receivedNow) {
    final idx = purchaseOrders.indexWhere((p) => p.id == poId);
    if (idx < 0) return;
    final po = purchaseOrders[idx];
    for (final entry in receivedNow.entries) {
      final lineIdx = po.lines.indexWhere((l) => l.productId == entry.key);
      if (lineIdx < 0 || entry.value <= 0) continue;
      po.lines[lineIdx].qtyReceived += entry.value;
      final prodIdx = products.indexWhere(
        (p) => p.id == entry.key && p.storeId == activeStoreId,
      );
      if (prodIdx >= 0) {
        products[prodIdx].stock += entry.value;
        _syncProductRecordToStores(products[prodIdx], 'PO_STOCK_RECEIVED');
      }
    }
    final allDone = po.lines.every((l) => l.qtyReceived >= l.qtyOrdered);
    po.status = allDone ? 'Received' : 'Partial';
    _syncPurchasing('purchase_orders', po.id, po.toJson(), 'PO_RECEIVED');
    logAudit('PO_RECEIVED', '${po.id} marked ${po.status}');
    notifyListeners();
  }

  List<SaleRecord> get storeSales =>
      sales.where((s) => s.storeId == activeStoreId).toList();

  List<SaleRecord> get completedSales =>
      storeSales.where((s) => !s.refunded).toList();

  double get grossSalesToday =>
      completedSales.fold(0.0, (s, r) => s + r.total);

  double get grossProfitToday =>
      completedSales.fold(0.0, (s, r) => s + r.grossProfit);

  double get averageTicketToday =>
      completedSales.isEmpty ? 0 : grossSalesToday / completedSales.length;

  Map<String, double> get salesByPaymentMethod {
    final map = <String, double>{};
    for (final s in completedSales) {
      for (final p in s.payments) {
        map[p.method] = (map[p.method] ?? 0) + p.amount;
      }
    }
    return map;
  }

  Map<String, double> get salesByCategory {
    final map = <String, double>{};
    for (final s in completedSales) {
      for (final item in s.items) {
        map[item.product.category] =
            (map[item.product.category] ?? 0) + item.lineSubtotal;
      }
    }
    return map;
  }

  List<MapEntry<String, int>> get topSellingItems {
    final counts = <String, int>{};
    for (final s in completedSales) {
      for (final item in s.items) {
        counts[item.product.name] =
            (counts[item.product.name] ?? 0) + item.quantity.ceil();
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted;
  }

  String fmt(double v) => '$currencySymbol${v.toStringAsFixed(2)}';

  String buildReceiptText(SaleRecord sale, {int width = 32}) {
    String pad(String left, String right) {
      final space = (width - left.length - right.length).clamp(1, width);
      return '$left${' ' * space}$right';
    }

    final line = '-' * width;
    final b = StringBuffer()
      ..writeln(activeStore.name.toUpperCase())
      ..writeln(activeStore.address)
      ..writeln('TIN: ${activeStore.tin}')
      ..writeln(activeStore.receiptHeader)
      ..writeln(line)
      ..writeln(pad('Receipt: ${sale.id}', sale.orderType))
      ..writeln(pad('Cashier: ${sale.cashierName}', sale.tableOrBuzzer ?? ''))
      ..writeln(
        'Date: ${sale.timestamp.toString().substring(0, 16)}',
      );
    if (sale.customer != null) {
      b.writeln(
        'Customer: ${sale.customer!.name} (${sale.customer!.points} pts)',
      );
    }
    b.writeln(line);
    for (final i in sale.items) {
      final name = i.variant == null
          ? i.product.name
          : '${i.product.name} (${i.variant!.name})';
      b.writeln(name);
      final qtyStr = i.product.soldByWeight
          ? '${i.quantity.toStringAsFixed(3)} ${i.product.unitLabel}'
          : '${i.quantity.toInt()} x ${fmt(i.effectiveUnitPrice)}';
      b.writeln(pad('  $qtyStr', fmt(i.lineSubtotal)));
      if (i.selectedModifiers.isNotEmpty) {
        b.writeln(
          '  + ${i.selectedModifiers.map((m) => m.name).join(', ')}',
        );
      }
    }
    b.writeln(line);
    b.writeln(pad('Subtotal', fmt(sale.subtotal)));
    if (sale.discountAmount > 0) {
      b.writeln(pad('Discount', '-${fmt(sale.discountAmount)}'));
    }
    if (sale.pointsRedeemedValue > 0) {
      b.writeln(pad('Loyalty Points', '-${fmt(sale.pointsRedeemedValue)}'));
    }
    if (sale.serviceCharge > 0) {
      b.writeln(pad('Service Charge', fmt(sale.serviceCharge)));
    }
    if (sale.taxAmount > 0) {
      b.writeln(pad('VAT (12%)', fmt(sale.taxAmount)));
    }
    b.writeln(pad('TOTAL DUE', fmt(sale.total)));
    b.writeln(line);
    for (final p in sale.payments) {
      b.writeln(pad('Paid (${p.method})', fmt(p.amount)));
    }
    b.writeln(pad('Change', fmt(sale.changeDue)));
    b.writeln(line);
    b.writeln(activeStore.receiptFooter);
    return b.toString();
  }

  Future<Directory> _localFileDirectory(String subdir) async {
    final baseDir = await getApplicationDocumentsDirectory();
    final safeStore =
        activeStoreId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dir = Directory('${baseDir.path}/zirtech_pos/$safeStore/$subdir');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String?> saveProductPhotoLocally(XFile picked) async {
    try {
      final dir = await _localFileDirectory('products');
      final rawName = picked.name;
      final dotIndex = rawName.lastIndexOf('.');
      final ext = (dotIndex > 0 && dotIndex < rawName.length - 1)
          ? rawName.substring(dotIndex).toLowerCase()
          : '.jpg';
      final dest = File(
        '${dir.path}/prod_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await File(picked.path).copy(dest.path);
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _persistJsonLine(
    String filename,
    Map<String, dynamic> value,
  ) async {
    final encoded = jsonEncode({
      'file': filename,
      'bucket': storageSettings.bucket,
      'record': value,
    });
    final bytes = utf8.encode(encoded).length;
    if (!canStoreBytes(bytes)) return false;

    final previous = _localJournalWrites[filename] ?? Future<void>.value();
    var success = false;
    final current = previous.catchError((_) {}).then((_) async {
      try {
        final dir = await _localFileDirectory('journals');
        final file = File('${dir.path}/$filename');
        await file.writeAsString(
          '$encoded\n',
          mode: FileMode.append,
          flush: true,
        );
        _recordStorageBytes(bytes);
        storageSettings.localTransactionCount++;
        success = true;
      } catch (_) {
        success = false;
      }
    });
    _localJournalWrites[filename] = current;
    await current;
    return success;
  }

  Future<bool> persistSale(SaleRecord sale) async {
    final saved = await _persistJsonLine('sales.jsonl', sale.toJson());
    if (!saved) return false;
    _syncPurchasing(
      'sales',
      sale.id,
      sale.toJson(),
      'POS_SALE_COMPLETED',
      storeIdOverride: sale.storeId,
    );
    return true;
  }

  Future<void> _loadLocalSales() async {
    if (_localSalesLoading) return;
    _localSalesLoading = true;
    try {
      final dir = await _localFileDirectory('journals');
      final file = File('${dir.path}/sales.jsonl');
      var added = false;
      if (await file.exists()) {
        final lines = await file.readAsLines();
        for (final line in lines) {
          if (line.trim().isEmpty) continue;
          final decoded = jsonDecode(line);
          if (decoded is Map && decoded['record'] is Map) {
            final sale = SaleRecord.fromJson(
              Map<String, dynamic>.from(decoded['record'] as Map),
            );
            if (sale.id.isNotEmpty &&
                !sales.any((s) => s.id == sale.id && s.storeId == sale.storeId)) {
              sales.add(sale);
              added = true;
            }
          }
        }
      }
      final ackFile = File('${dir.path}/sales_ack.json');
      if (await ackFile.exists()) {
        final ackDecoded = jsonDecode(await ackFile.readAsString());
        if (ackDecoded is List) {
          _cloudAcknowledgedSaleKeys.addAll(ackDecoded.map((e) => '$e'));
        }
      }
      _localSalesLoaded = true;
      if (added) {
        sales.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        notifyListeners();
      }
    } catch (_) {
    } finally {
      _localSalesLoading = false;
    }
  }

  Future<bool> _markSaleCloudAcknowledged(String storeId, String saleId) async {
    final key = '$storeId|$saleId';
    if (_cloudAcknowledgedSaleKeys.contains(key)) return true;
    _cloudAcknowledgedSaleKeys.add(key);
    try {
      final dir = await _localFileDirectory('journals');
      final file = File('${dir.path}/sales_ack.json');
      await file.writeAsString(
        jsonEncode(_cloudAcknowledgedSaleKeys.toList()),
        flush: true,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _replayUnacknowledgedLocalSales() {
    for (final sale in sales) {
      final key = '${sale.storeId}|${sale.id}';
      if (!_cloudAcknowledgedSaleKeys.contains(key)) {
        _syncPurchasing(
          'sales',
          sale.id,
          sale.toJson(),
          'POS_SALE_REPLAYED',
          storeIdOverride: sale.storeId,
        );
      }
    }
  }
}
