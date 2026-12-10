import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<int, IconData> _kAllowedProductIcons = <int, IconData>{
  0xe3a0: Icons.inventory_2_rounded,
  0xe56c: Icons.restaurant_rounded,
  0xe541: Icons.local_cafe_rounded,
  0xe547: Icons.local_bar_rounded,
  0xe559: Icons.local_grocery_store_rounded,
  0xe8cc: Icons.shopping_bag_rounded,
  0xe1b1: Icons.devices_rounded,
  0xe3f4: Icons.checkroom_rounded,
  0xe532: Icons.spa_rounded,
  0xe8f9: Icons.star_rounded,
};

IconData _iconDataFromCodePoint(int codePoint) {
  return _kAllowedProductIcons[codePoint] ?? Icons.inventory_2_rounded;
}

int _parseEpochMs(String? iso) {
  if (iso == null || iso.trim().isEmpty) return 0;
  return DateTime.tryParse(iso)?.millisecondsSinceEpoch ?? 0;
}

class Esp32ScaleReading {
  final double weightKg;
  final bool stable;
  final bool connected;
  final String unit;
  final String rawLine;
  final String updatedAtIso;

  const Esp32ScaleReading({
    required this.weightKg,
    required this.stable,
    required this.connected,
    this.unit = 'kg',
    this.rawLine = '',
    required this.updatedAtIso,
  });

  Esp32ScaleReading copyWith({
    double? weightKg,
    bool? stable,
    bool? connected,
    String? unit,
    String? rawLine,
    String? updatedAtIso,
  }) {
    return Esp32ScaleReading(
      weightKg: weightKg ?? this.weightKg,
      stable: stable ?? this.stable,
      connected: connected ?? this.connected,
      unit: unit ?? this.unit,
      rawLine: rawLine ?? this.rawLine,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
    );
  }
}

class Esp32ScaleClient {
  final String ip;
  final int port;
  final void Function(Esp32ScaleReading reading) onUpdate;

  Timer? _timer;
  bool _busy = false;
  http.Client? _httpClient;

  Esp32ScaleClient({
    required this.ip,
    this.port = 80,
    required this.onUpdate,
  });

  void start({Duration interval = const Duration(milliseconds: 900)}) {
    stop();
    _httpClient = http.Client();
    _timer = Timer.periodic(interval, (_) {
      unawaited(pollOnce());
    });
    unawaited(pollOnce());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _httpClient?.close();
    _httpClient = null;
    _busy = false;
  }

  Future<void> pollOnce() async {
    if (_busy) return;
    final trimmedIp = ip.trim();
    if (trimmedIp.isEmpty) return;

    _busy = true;
    final client = _httpClient ?? http.Client();
    try {
      final uri = Uri.parse('http://$trimmedIp:$port/weight');
      final res = await client.get(uri).timeout(const Duration(seconds: 2));
      if (res.statusCode == 200) {
        final body = res.body.trim();
        double weight = 0.0;
        bool stable = false;
        String unit = 'kg';

        final numMatch = RegExp(r'(-?\d+(?:\.\d+)?)').firstMatch(body);
        if (numMatch != null) {
          weight = double.tryParse(numMatch.group(1)!) ?? 0.0;
        }
        final lower = body.toLowerCase();
        if (lower.contains('lbs') || lower.contains('lb')) {
          unit = 'lb';
        } else if (lower.contains('g') && !lower.contains('kg')) {
          unit = 'g';
        }
        stable = body.toUpperCase().contains('ST') ||
            lower.contains('stable') ||
            !body.toUpperCase().contains('US');

        onUpdate(
          Esp32ScaleReading(
            weightKg: weight,
            stable: stable,
            connected: true,
            unit: unit,
            rawLine: body,
            updatedAtIso: DateTime.now().toIso8601String(),
          ),
        );
      } else {
        onUpdate(
          Esp32ScaleReading(
            weightKg: 0.0,
            stable: false,
            connected: false,
            rawLine: 'HTTP ${res.statusCode}',
            updatedAtIso: DateTime.now().toIso8601String(),
          ),
        );
      }
    } catch (e) {
      onUpdate(
        Esp32ScaleReading(
          weightKg: 0.0,
          stable: false,
          connected: false,
          rawLine: e.toString(),
          updatedAtIso: DateTime.now().toIso8601String(),
        ),
      );
    } finally {
      if (_httpClient == null) {
        client.close();
      }
      _busy = false;
    }
  }
}

enum StaffRole { cashier, manager, admin }

class StoreLocation {
  final String id;
  final String name;
  final String address;
  final String phone;
  final String tin;
  final String receiptFooter;
  final String updatedAtIso;

  StoreLocation({
    required this.id,
    required this.name,
    required this.address,
    this.phone = '',
    this.tin = '',
    this.receiptFooter = 'Thank you for your business!',
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  StoreLocation copyWith({
    String? id,
    String? name,
    String? address,
    String? phone,
    String? tin,
    String? receiptFooter,
    String? updatedAtIso,
  }) {
    return StoreLocation(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      tin: tin ?? this.tin,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'phone': phone,
        'tin': tin,
        'receiptFooter': receiptFooter,
        'updatedAtIso': updatedAtIso,
      };

  factory StoreLocation.fromJson(Map<String, dynamic> json) => StoreLocation(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Store',
        address: json['address']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        tin: json['tin']?.toString() ?? '',
        receiptFooter: json['receiptFooter']?.toString() ?? 'Thank you for your business!',
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class StoreOwnerAccount {
  final String id;
  final String username;
  final String password;
  final String storeName;
  final String storeId;
  final String ownerName;
  final String email;
  final String licenseKey;
  final String? expiresAtIso;
  final String updatedAtIso;

  StoreOwnerAccount({
    required this.id,
    required this.username,
    required this.password,
    required this.storeName,
    required this.storeId,
    required this.ownerName,
    this.email = '',
    this.licenseKey = '',
    this.expiresAtIso,
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  StoreOwnerAccount copyWith({
    String? id,
    String? username,
    String? password,
    String? storeName,
    String? storeId,
    String? ownerName,
    String? email,
    String? licenseKey,
    String? expiresAtIso,
    String? updatedAtIso,
  }) {
    return StoreOwnerAccount(
      id: id ?? this.id,
      username: username ?? this.username,
      password: password ?? this.password,
      storeName: storeName ?? this.storeName,
      storeId: storeId ?? this.storeId,
      ownerName: ownerName ?? this.ownerName,
      email: email ?? this.email,
      licenseKey: licenseKey ?? this.licenseKey,
      expiresAtIso: expiresAtIso ?? this.expiresAtIso,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'password': password,
        'storeName': storeName,
        'storeId': storeId,
        'ownerName': ownerName,
        'email': email,
        'licenseKey': licenseKey,
        'expiresAtIso': expiresAtIso,
        'updatedAtIso': updatedAtIso,
      };

  factory StoreOwnerAccount.fromJson(Map<String, dynamic> json) => StoreOwnerAccount(
        id: json['id']?.toString() ?? '',
        username: json['username']?.toString() ?? '',
        password: json['password']?.toString() ?? '',
        storeName: json['storeName']?.toString() ?? '',
        storeId: json['storeId']?.toString() ?? 'default',
        ownerName: json['ownerName']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        licenseKey: json['licenseKey']?.toString() ?? '',
        expiresAtIso: json['expiresAtIso']?.toString(),
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class UserAccount {
  final String id;
  final String name;
  final String pin;
  final StaffRole role;
  final String storeId;
  final bool active;
  final String updatedAtIso;

  UserAccount({
    required this.id,
    required this.name,
    required this.pin,
    required this.role,
    this.storeId = 'default',
    this.active = true,
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  UserAccount copyWith({
    String? id,
    String? name,
    String? pin,
    StaffRole? role,
    String? storeId,
    bool? active,
    String? updatedAtIso,
  }) {
    return UserAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      pin: pin ?? this.pin,
      role: role ?? this.role,
      storeId: storeId ?? this.storeId,
      active: active ?? this.active,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'pin': pin,
        'role': role.name,
        'storeId': storeId,
        'active': active,
        'updatedAtIso': updatedAtIso,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        pin: json['pin']?.toString() ?? '',
        role: StaffRole.values.firstWhere(
          (e) => e.name == json['role']?.toString(),
          orElse: () => StaffRole.cashier,
        ),
        storeId: json['storeId']?.toString() ?? 'default',
        active: json['active'] as bool? ?? true,
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class ProductVariant {
  final String id;
  final String name;
  final double priceDelta;
  final double? overridePrice;
  final String sku;

  const ProductVariant({
    required this.id,
    required this.name,
    this.priceDelta = 0.0,
    this.overridePrice,
    this.sku = '',
  });

  double resolvePrice(double basePrice) => overridePrice ?? (basePrice + priceDelta);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'priceDelta': priceDelta,
        'overridePrice': overridePrice,
        'sku': sku,
      };

  factory ProductVariant.fromJson(Map<String, dynamic> json) => ProductVariant(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        priceDelta: (json['priceDelta'] as num?)?.toDouble() ?? 0.0,
        overridePrice: (json['overridePrice'] as num?)?.toDouble(),
        sku: json['sku']?.toString() ?? '',
      );
}

class ModifierOption {
  final String id;
  final String name;
  final double priceDelta;

  const ModifierOption({
    required this.id,
    required this.name,
    this.priceDelta = 0.0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'priceDelta': priceDelta,
      };

  factory ModifierOption.fromJson(Map<String, dynamic> json) => ModifierOption(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        priceDelta: (json['priceDelta'] as num?)?.toDouble() ?? 0.0,
      );
}

class ModifierGroup {
  final String id;
  final String name;
  final bool requiredSelection;
  final bool multiSelect;
  final List<ModifierOption> options;

  const ModifierGroup({
    required this.id,
    required this.name,
    this.requiredSelection = false,
    this.multiSelect = true,
    this.options = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'requiredSelection': requiredSelection,
        'multiSelect': multiSelect,
        'options': options.map((o) => o.toJson()).toList(),
      };

  factory ModifierGroup.fromJson(Map<String, dynamic> json) => ModifierGroup(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        requiredSelection: json['requiredSelection'] as bool? ?? false,
        multiSelect: json['multiSelect'] as bool? ?? true,
        options: (json['options'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => ModifierOption.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );
}

class CompositeComponent {
  final String productId;
  final double quantity;

  const CompositeComponent({
    required this.productId,
    required this.quantity,
  });

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'quantity': quantity,
      };

  factory CompositeComponent.fromJson(Map<String, dynamic> json) => CompositeComponent(
        productId: json['productId']?.toString() ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
      );
}

class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double cost;
  final double stock;
  final String unit;
  final String sku;
  final String barcode;
  final IconData icon;
  final String? imagePath;
  final bool isComposite;
  final List<CompositeComponent> components;
  final List<ProductVariant> variants;
  final List<ModifierGroup> modifierGroups;
  final bool trackInventory;
  final String storeId;
  final String updatedAtIso;

  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.cost = 0.0,
    required this.stock,
    this.unit = 'pc',
    this.sku = '',
    this.barcode = '',
    this.icon = Icons.inventory_2_rounded,
    this.imagePath,
    this.isComposite = false,
    this.components = const [],
    this.variants = const [],
    this.modifierGroups = const [],
    this.trackInventory = true,
    this.storeId = 'default',
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  Product copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    double? cost,
    double? stock,
    String? unit,
    String? sku,
    String? barcode,
    IconData? icon,
    String? imagePath,
    bool? isComposite,
    List<CompositeComponent>? components,
    List<ProductVariant>? variants,
    List<ModifierGroup>? modifierGroups,
    bool? trackInventory,
    String? storeId,
    String? updatedAtIso,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      cost: cost ?? this.cost,
      stock: stock ?? this.stock,
      unit: unit ?? this.unit,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      icon: icon ?? this.icon,
      imagePath: imagePath ?? this.imagePath,
      isComposite: isComposite ?? this.isComposite,
      components: components ?? this.components,
      variants: variants ?? this.variants,
      modifierGroups: modifierGroups ?? this.modifierGroups,
      trackInventory: trackInventory ?? this.trackInventory,
      storeId: storeId ?? this.storeId,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'sku': sku,
        'barcode': barcode,
        'iconCodePoint': icon.codePoint,
        'imagePath': imagePath,
        'isComposite': isComposite,
        'components': components.map((c) => c.toJson()).toList(),
        'variants': variants.map((v) => v.toJson()).toList(),
        'modifierGroups': modifierGroups.map((g) => g.toJson()).toList(),
        'trackInventory': trackInventory,
        'storeId': storeId,
        'updatedAtIso': updatedAtIso,
      };

  factory Product.fromJson(Map<String, dynamic> json) {
    final codePoint = (json['iconCodePoint'] as num?)?.toInt() ?? Icons.inventory_2_rounded.codePoint;
    return Product(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'General',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      cost: (json['cost'] as num?)?.toDouble() ?? 0.0,
      stock: (json['stock'] as num?)?.toDouble() ?? 0.0,
      unit: json['unit']?.toString() ?? 'pc',
      sku: json['sku']?.toString() ?? '',
      barcode: json['barcode']?.toString() ?? '',
      icon: _iconDataFromCodePoint(codePoint),
      imagePath: json['imagePath']?.toString(),
      isComposite: json['isComposite'] as bool? ?? false,
      components: (json['components'] as List<dynamic>? ?? const [])
          .whereType()
          .map((m) => CompositeComponent.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      variants: (json['variants'] as List<dynamic>? ?? const [])
          .whereType()
          .map((m) => ProductVariant.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      modifierGroups: (json['modifierGroups'] as List<dynamic>? ?? const [])
          .whereType()
          .map((m) => ModifierGroup.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      trackInventory: json['trackInventory'] as bool? ?? true,
      storeId: json['storeId']?.toString() ?? 'default',
      updatedAtIso: json['updatedAtIso']?.toString(),
    );
  }
}

class CartItem {
  final Product product;
  final double quantity;
  final ProductVariant? selectedVariant;
  final List<ModifierOption> selectedModifiers;
  final String? note;

  const CartItem({
    required this.product,
    required this.quantity,
    this.selectedVariant,
    this.selectedModifiers = const [],
    this.note,
  });

  double get unitPrice {
    final base = selectedVariant != null
        ? selectedVariant!.resolvePrice(product.price)
        : product.price;
    final mods = selectedModifiers.fold<double>(0.0, (sum, m) => sum + m.priceDelta);
    return base + mods;
  }

  double get lineTotal => unitPrice * quantity;

  String get configurationKey {
    final modIds = selectedModifiers.map((m) => m.id).toList()..sort();
    return '${product.id}|${selectedVariant?.id ?? ''}|${modIds.join(',')}|${note ?? ''}';
  }

  String get displaySubtitle {
    final parts = <String>[];
    if (selectedVariant != null) parts.add(selectedVariant!.name);
    if (selectedModifiers.isNotEmpty) {
      parts.add(selectedModifiers.map((m) => m.name).join(', '));
    }
    if (note != null && note!.trim().isNotEmpty) parts.add('Note: ${note!.trim()}');
    return parts.join(' • ');
  }

  CartItem copyWith({
    Product? product,
    double? quantity,
    ProductVariant? selectedVariant,
    List<ModifierOption>? selectedModifiers,
    String? note,
  }) {
    return CartItem(
      product: product ?? this.product,
      quantity: quantity ?? this.quantity,
      selectedVariant: selectedVariant ?? this.selectedVariant,
      selectedModifiers: selectedModifiers ?? this.selectedModifiers,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'quantity': quantity,
        'selectedVariant': selectedVariant?.toJson(),
        'selectedModifiers': selectedModifiers.map((m) => m.toJson()).toList(),
        'note': note,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final rawVariant = json['selectedVariant'];
    return CartItem(
      product: Product.fromJson(Map<String, dynamic>.from(json['product'] as Map? ?? {})),
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      selectedVariant: rawVariant is Map
          ? ProductVariant.fromJson(Map<String, dynamic>.from(rawVariant))
          : null,
      selectedModifiers: (json['selectedModifiers'] as List<dynamic>? ?? const [])
          .whereType()
          .map((m) => ModifierOption.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      note: json['note']?.toString(),
    );
  }
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final String email;
  final int points;
  final double totalSpent;
  final String storeId;
  final String updatedAtIso;

  Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.points = 0,
    this.totalSpent = 0.0,
    this.storeId = 'default',
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  Customer copyWith({
    String? id,
    String? name,
    String? phone,
    String? email,
    int? points,
    double? totalSpent,
    String? storeId,
    String? updatedAtIso,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      points: points ?? this.points,
      totalSpent: totalSpent ?? this.totalSpent,
      storeId: storeId ?? this.storeId,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'points': points,
        'totalSpent': totalSpent,
        'storeId': storeId,
        'updatedAtIso': updatedAtIso,
      };

  factory Customer.fromJson(Map<String, dynamic> json) => Customer(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        points: (json['points'] as num?)?.toInt() ?? 0,
        totalSpent: (json['totalSpent'] as num?)?.toDouble() ?? 0.0,
        storeId: json['storeId']?.toString() ?? 'default',
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class DiscountRule {
  final String id;
  final String code;
  final String label;
  final bool isPercentage;
  final double value;
  final bool active;

  const DiscountRule({
    required this.id,
    required this.code,
    required this.label,
    required this.isPercentage,
    required this.value,
    this.active = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'label': label,
        'isPercentage': isPercentage,
        'value': value,
        'active': active,
      };

  factory DiscountRule.fromJson(Map<String, dynamic> json) => DiscountRule(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        isPercentage: json['isPercentage'] as bool? ?? true,
        value: (json['value'] as num?)?.toDouble() ?? 0.0,
        active: json['active'] as bool? ?? true,
      );
}

class PaymentSplit {
  final String method;
  final double amount;
  final String? reference;

  const PaymentSplit({
    required this.method,
    required this.amount,
    this.reference,
  });

  Map<String, dynamic> toJson() => {
        'method': method,
        'amount': amount,
        'reference': reference,
      };

  factory PaymentSplit.fromJson(Map<String, dynamic> json) => PaymentSplit(
        method: json['method']?.toString() ?? 'Cash',
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        reference: json['reference']?.toString(),
      );
}

class SaleRecord {
  final String id;
  final String dateIso;
  final List<CartItem> items;
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final double total;
  final String paymentMethod;
  final List<PaymentSplit> splits;
  final double amountTendered;
  final double changeAmount;
  final String? customerId;
  final String? customerName;
  final String cashierName;
  final String storeId;
  final bool refunded;
  final String? refundReason;
  final String? refundedAtIso;
  final bool syncedToCloud;

  const SaleRecord({
    required this.id,
    required this.dateIso,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.taxAmount,
    required this.total,
    required this.paymentMethod,
    this.splits = const [],
    this.amountTendered = 0.0,
    this.changeAmount = 0.0,
    this.customerId,
    this.customerName,
    this.cashierName = 'Cashier',
    this.storeId = 'default',
    this.refunded = false,
    this.refundReason,
    this.refundedAtIso,
    this.syncedToCloud = false,
  });

  SaleRecord copyWith({
    String? id,
    String? dateIso,
    List<CartItem>? items,
    double? subtotal,
    double? discountAmount,
    double? taxAmount,
    double? total,
    String? paymentMethod,
    List<PaymentSplit>? splits,
    double? amountTendered,
    double? changeAmount,
    String? customerId,
    String? customerName,
    String? cashierName,
    String? storeId,
    bool? refunded,
    String? refundReason,
    String? refundedAtIso,
    bool? syncedToCloud,
  }) {
    return SaleRecord(
      id: id ?? this.id,
      dateIso: dateIso ?? this.dateIso,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      discountAmount: discountAmount ?? this.discountAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      total: total ?? this.total,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      splits: splits ?? this.splits,
      amountTendered: amountTendered ?? this.amountTendered,
      changeAmount: changeAmount ?? this.changeAmount,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      cashierName: cashierName ?? this.cashierName,
      storeId: storeId ?? this.storeId,
      refunded: refunded ?? this.refunded,
      refundReason: refundReason ?? this.refundReason,
      refundedAtIso: refundedAtIso ?? this.refundedAtIso,
      syncedToCloud: syncedToCloud ?? this.syncedToCloud,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateIso': dateIso,
        'items': items.map((i) => i.toJson()).toList(),
        'subtotal': subtotal,
        'discountAmount': discountAmount,
        'taxAmount': taxAmount,
        'total': total,
        'paymentMethod': paymentMethod,
        'splits': splits.map((s) => s.toJson()).toList(),
        'amountTendered': amountTendered,
        'changeAmount': changeAmount,
        'customerId': customerId,
        'customerName': customerName,
        'cashierName': cashierName,
        'storeId': storeId,
        'refunded': refunded,
        'refundReason': refundReason,
        'refundedAtIso': refundedAtIso,
        'syncedToCloud': syncedToCloud,
      };

  factory SaleRecord.fromJson(Map<String, dynamic> json) => SaleRecord(
        id: json['id']?.toString() ?? '',
        dateIso: json['dateIso']?.toString() ?? DateTime.now().toIso8601String(),
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => CartItem.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
        discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
        taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? 0.0,
        total: (json['total'] as num?)?.toDouble() ?? 0.0,
        paymentMethod: json['paymentMethod']?.toString() ?? 'Cash',
        splits: (json['splits'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => PaymentSplit.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        amountTendered: (json['amountTendered'] as num?)?.toDouble() ?? 0.0,
        changeAmount: (json['changeAmount'] as num?)?.toDouble() ?? 0.0,
        customerId: json['customerId']?.toString(),
        customerName: json['customerName']?.toString(),
        cashierName: json['cashierName']?.toString() ?? 'Cashier',
        storeId: json['storeId']?.toString() ?? 'default',
        refunded: json['refunded'] as bool? ?? false,
        refundReason: json['refundReason']?.toString(),
        refundedAtIso: json['refundedAtIso']?.toString(),
        syncedToCloud: json['syncedToCloud'] as bool? ?? false,
      );
}

class ParkedCart {
  final String id;
  final String label;
  final String createdAtIso;
  final List<CartItem> items;
  final String? customerId;
  final String? discountCode;
  final double manualDiscount;
  final String storeId;

  const ParkedCart({
    required this.id,
    required this.label,
    required this.createdAtIso,
    required this.items,
    this.customerId,
    this.discountCode,
    this.manualDiscount = 0.0,
    this.storeId = 'default',
  });

  double get total => items.fold<double>(0.0, (sum, i) => sum + i.lineTotal);

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'createdAtIso': createdAtIso,
        'items': items.map((i) => i.toJson()).toList(),
        'customerId': customerId,
        'discountCode': discountCode,
        'manualDiscount': manualDiscount,
        'storeId': storeId,
      };

  factory ParkedCart.fromJson(Map<String, dynamic> json) => ParkedCart(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Order',
        createdAtIso: json['createdAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => CartItem.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        customerId: json['customerId']?.toString(),
        discountCode: json['discountCode']?.toString(),
        manualDiscount: (json['manualDiscount'] as num?)?.toDouble() ?? 0.0,
        storeId: json['storeId']?.toString() ?? 'default',
      );
}

class KitchenTicket {
  final String id;
  final String saleId;
  final String orderLabel;
  final String createdAtIso;
  final List<CartItem> items;
  final String status; // 'queued', 'preparing', 'ready', 'served'
  final String storeId;

  const KitchenTicket({
    required this.id,
    required this.saleId,
    required this.orderLabel,
    required this.createdAtIso,
    required this.items,
    this.status = 'queued',
    this.storeId = 'default',
  });

  KitchenTicket copyWith({
    String? id,
    String? saleId,
    String? orderLabel,
    String? createdAtIso,
    List<CartItem>? items,
    String? status,
    String? storeId,
  }) {
    return KitchenTicket(
      id: id ?? this.id,
      saleId: saleId ?? this.saleId,
      orderLabel: orderLabel ?? this.orderLabel,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      items: items ?? this.items,
      status: status ?? this.status,
      storeId: storeId ?? this.storeId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'saleId': saleId,
        'orderLabel': orderLabel,
        'createdAtIso': createdAtIso,
        'items': items.map((i) => i.toJson()).toList(),
        'status': status,
        'storeId': storeId,
      };

  factory KitchenTicket.fromJson(Map<String, dynamic> json) => KitchenTicket(
        id: json['id']?.toString() ?? '',
        saleId: json['saleId']?.toString() ?? '',
        orderLabel: json['orderLabel']?.toString() ?? '',
        createdAtIso: json['createdAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => CartItem.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        status: json['status']?.toString() ?? 'queued',
        storeId: json['storeId']?.toString() ?? 'default',
      );
}

class CashMovement {
  final String id;
  final String timestampIso;
  final bool isCashIn;
  final double amount;
  final String reason;

  const CashMovement({
    required this.id,
    required this.timestampIso,
    required this.isCashIn,
    required this.amount,
    required this.reason,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestampIso': timestampIso,
        'isCashIn': isCashIn,
        'amount': amount,
        'reason': reason,
      };

  factory CashMovement.fromJson(Map<String, dynamic> json) => CashMovement(
        id: json['id']?.toString() ?? '',
        timestampIso: json['timestampIso']?.toString() ?? DateTime.now().toIso8601String(),
        isCashIn: json['isCashIn'] as bool? ?? true,
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        reason: json['reason']?.toString() ?? '',
      );
}

class ShiftSession {
  final String id;
  final String openedAtIso;
  final String? closedAtIso;
  final String openedBy;
  final String? closedBy;
  final double openingFloat;
  final double? countedCash;
  final double? expectedCash;
  final List<CashMovement> movements;
  final String storeId;
  final String updatedAtIso;

  ShiftSession({
    required this.id,
    required this.openedAtIso,
    this.closedAtIso,
    required this.openedBy,
    this.closedBy,
    required this.openingFloat,
    this.countedCash,
    this.expectedCash,
    this.movements = const [],
    this.storeId = 'default',
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  bool get isOpen => closedAtIso == null;

  double get cashMovementsNet => movements.fold<double>(
        0.0,
        (sum, m) => sum + (m.isCashIn ? m.amount : -m.amount),
      );

  ShiftSession copyWith({
    String? id,
    String? openedAtIso,
    String? closedAtIso,
    String? openedBy,
    String? closedBy,
    double? openingFloat,
    double? countedCash,
    double? expectedCash,
    List<CashMovement>? movements,
    String? storeId,
    String? updatedAtIso,
  }) {
    return ShiftSession(
      id: id ?? this.id,
      openedAtIso: openedAtIso ?? this.openedAtIso,
      closedAtIso: closedAtIso ?? this.closedAtIso,
      openedBy: openedBy ?? this.openedBy,
      closedBy: closedBy ?? this.closedBy,
      openingFloat: openingFloat ?? this.openingFloat,
      countedCash: countedCash ?? this.countedCash,
      expectedCash: expectedCash ?? this.expectedCash,
      movements: movements ?? this.movements,
      storeId: storeId ?? this.storeId,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'openedAtIso': openedAtIso,
        'closedAtIso': closedAtIso,
        'openedBy': openedBy,
        'closedBy': closedBy,
        'openingFloat': openingFloat,
        'countedCash': countedCash,
        'expectedCash': expectedCash,
        'movements': movements.map((m) => m.toJson()).toList(),
        'storeId': storeId,
        'updatedAtIso': updatedAtIso,
      };

  factory ShiftSession.fromJson(Map<String, dynamic> json) => ShiftSession(
        id: json['id']?.toString() ?? '',
        openedAtIso: json['openedAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        closedAtIso: json['closedAtIso']?.toString(),
        openedBy: json['openedBy']?.toString() ?? 'Cashier',
        closedBy: json['closedBy']?.toString(),
        openingFloat: (json['openingFloat'] as num?)?.toDouble() ?? 0.0,
        countedCash: (json['countedCash'] as num?)?.toDouble(),
        expectedCash: (json['expectedCash'] as num?)?.toDouble(),
        movements: (json['movements'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => CashMovement.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        storeId: json['storeId']?.toString() ?? 'default',
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class StockAdjustment {
  final String id;
  final String dateIso;
  final String productId;
  final String productName;
  final double delta;
  final String reason;
  final String actorName;
  final String storeId;

  const StockAdjustment({
    required this.id,
    required this.dateIso,
    required this.productId,
    required this.productName,
    required this.delta,
    required this.reason,
    required this.actorName,
    this.storeId = 'default',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateIso': dateIso,
        'productId': productId,
        'productName': productName,
        'delta': delta,
        'reason': reason,
        'actorName': actorName,
        'storeId': storeId,
      };

  factory StockAdjustment.fromJson(Map<String, dynamic> json) => StockAdjustment(
        id: json['id']?.toString() ?? '',
        dateIso: json['dateIso']?.toString() ?? DateTime.now().toIso8601String(),
        productId: json['productId']?.toString() ?? '',
        productName: json['productName']?.toString() ?? '',
        delta: (json['delta'] as num?)?.toDouble() ?? 0.0,
        reason: json['reason']?.toString() ?? '',
        actorName: json['actorName']?.toString() ?? '',
        storeId: json['storeId']?.toString() ?? 'default',
      );
}

class PurchaseOrderItem {
  final String productId;
  final String productName;
  final double quantity;
  final double unitCost;

  const PurchaseOrderItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitCost,
  });

  double get lineTotal => quantity * unitCost;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'productName': productName,
        'quantity': quantity,
        'unitCost': unitCost,
      };

  factory PurchaseOrderItem.fromJson(Map<String, dynamic> json) => PurchaseOrderItem(
        productId: json['productId']?.toString() ?? '',
        productName: json['productName']?.toString() ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
        unitCost: (json['unitCost'] as num?)?.toDouble() ?? 0.0,
      );
}

class PurchaseOrder {
  final String id;
  final String supplierName;
  final String createdAtIso;
  final String? receivedAtIso;
  final String status; // 'draft', 'ordered', 'received'
  final List<PurchaseOrderItem> items;
  final String storeId;

  const PurchaseOrder({
    required this.id,
    required this.supplierName,
    required this.createdAtIso,
    this.receivedAtIso,
    this.status = 'ordered',
    required this.items,
    this.storeId = 'default',
  });

  double get totalCost => items.fold<double>(0.0, (sum, i) => sum + i.lineTotal);

  PurchaseOrder copyWith({
    String? id,
    String? supplierName,
    String? createdAtIso,
    String? receivedAtIso,
    String? status,
    List<PurchaseOrderItem>? items,
    String? storeId,
  }) {
    return PurchaseOrder(
      id: id ?? this.id,
      supplierName: supplierName ?? this.supplierName,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      receivedAtIso: receivedAtIso ?? this.receivedAtIso,
      status: status ?? this.status,
      items: items ?? this.items,
      storeId: storeId ?? this.storeId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'supplierName': supplierName,
        'createdAtIso': createdAtIso,
        'receivedAtIso': receivedAtIso,
        'status': status,
        'items': items.map((i) => i.toJson()).toList(),
        'storeId': storeId,
      };

  factory PurchaseOrder.fromJson(Map<String, dynamic> json) => PurchaseOrder(
        id: json['id']?.toString() ?? '',
        supplierName: json['supplierName']?.toString() ?? '',
        createdAtIso: json['createdAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        receivedAtIso: json['receivedAtIso']?.toString(),
        status: json['status']?.toString() ?? 'ordered',
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType()
            .map((m) => PurchaseOrderItem.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        storeId: json['storeId']?.toString() ?? 'default',
      );
}

class PrinterDevice {
  final String id;
  final String name;
  final String connectionType; // 'bluetooth', 'network', 'usb'
  final String address; // MAC address or IP:port
  final int paperWidthMm; // 58 or 80
  final String role; // 'receipt', 'kitchen', 'both'
  final bool enabled;

  const PrinterDevice({
    required this.id,
    required this.name,
    this.connectionType = 'bluetooth',
    required this.address,
    this.paperWidthMm = 80,
    this.role = 'receipt',
    this.enabled = true,
  });

  PrinterDevice copyWith({
    String? id,
    String? name,
    String? connectionType,
    String? address,
    int? paperWidthMm,
    String? role,
    bool? enabled,
  }) {
    return PrinterDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      connectionType: connectionType ?? this.connectionType,
      address: address ?? this.address,
      paperWidthMm: paperWidthMm ?? this.paperWidthMm,
      role: role ?? this.role,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'connectionType': connectionType,
        'address': address,
        'paperWidthMm': paperWidthMm,
        'role': role,
        'enabled': enabled,
      };

  factory PrinterDevice.fromJson(Map<String, dynamic> json) => PrinterDevice(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Thermal Printer',
        connectionType: json['connectionType']?.toString() ?? 'bluetooth',
        address: json['address']?.toString() ?? '',
        paperWidthMm: (json['paperWidthMm'] as num?)?.toInt() ?? 80,
        role: json['role']?.toString() ?? 'receipt',
        enabled: json['enabled'] as bool? ?? true,
      );
}

class IntegrationSettings {
  final bool mayaEnabled;
  final String mayaPublicKey;
  final String mayaSecretKey;
  final bool ecpayEnabled;
  final String ecpayMerchantId;
  final String ecpayAesKey;
  final bool gcashEnabled;
  final String gcashMerchantId;

  const IntegrationSettings({
    this.mayaEnabled = false,
    this.mayaPublicKey = '',
    this.mayaSecretKey = '',
    this.ecpayEnabled = false,
    this.ecpayMerchantId = '',
    this.ecpayAesKey = '',
    this.gcashEnabled = false,
    this.gcashMerchantId = '',
  });

  IntegrationSettings copyWith({
    bool? mayaEnabled,
    String? mayaPublicKey,
    String? mayaSecretKey,
    bool? ecpayEnabled,
    String? ecpayMerchantId,
    String? ecpayAesKey,
    bool? gcashEnabled,
    String? gcashMerchantId,
  }) {
    return IntegrationSettings(
      mayaEnabled: mayaEnabled ?? this.mayaEnabled,
      mayaPublicKey: mayaPublicKey ?? this.mayaPublicKey,
      mayaSecretKey: mayaSecretKey ?? this.mayaSecretKey,
      ecpayEnabled: ecpayEnabled ?? this.ecpayEnabled,
      ecpayMerchantId: ecpayMerchantId ?? this.ecpayMerchantId,
      ecpayAesKey: ecpayAesKey ?? this.ecpayAesKey,
      gcashEnabled: gcashEnabled ?? this.gcashEnabled,
      gcashMerchantId: gcashMerchantId ?? this.gcashMerchantId,
    );
  }

  Map<String, dynamic> toJson() => {
        'mayaEnabled': mayaEnabled,
        'mayaPublicKey': mayaPublicKey,
        'mayaSecretKey': mayaSecretKey,
        'ecpayEnabled': ecpayEnabled,
        'ecpayMerchantId': ecpayMerchantId,
        'ecpayAesKey': ecpayAesKey,
        'gcashEnabled': gcashEnabled,
        'gcashMerchantId': gcashMerchantId,
      };

  factory IntegrationSettings.fromJson(Map<String, dynamic> json) => IntegrationSettings(
        mayaEnabled: json['mayaEnabled'] as bool? ?? false,
        mayaPublicKey: json['mayaPublicKey']?.toString() ?? '',
        mayaSecretKey: json['mayaSecretKey']?.toString() ?? '',
        ecpayEnabled: json['ecpayEnabled'] as bool? ?? false,
        ecpayMerchantId: json['ecpayMerchantId']?.toString() ?? '',
        ecpayAesKey: json['ecpayAesKey']?.toString() ?? '',
        gcashEnabled: json['gcashEnabled'] as bool? ?? false,
        gcashMerchantId: json['gcashMerchantId']?.toString() ?? '',
      );
}

class StorageSettings {
  final int storageQuotaMb;
  final double storageUsedMb;
  final String? lastQuotaUpdateIso;
  final String? updatedAtIso;

  StorageSettings({
    this.storageQuotaMb = 500,
    this.storageUsedMb = 0.0,
    this.lastQuotaUpdateIso,
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

  StorageSettings copyWith({
    int? storageQuotaMb,
    double? storageUsedMb,
    String? lastQuotaUpdateIso,
    String? updatedAtIso,
  }) {
    return StorageSettings(
      storageQuotaMb: storageQuotaMb ?? this.storageQuotaMb,
      storageUsedMb: storageUsedMb ?? this.storageUsedMb,
      lastQuotaUpdateIso: lastQuotaUpdateIso ?? this.lastQuotaUpdateIso,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'storageQuotaMb': storageQuotaMb,
        'storageUsedMb': storageUsedMb,
        'lastQuotaUpdateIso': lastQuotaUpdateIso,
        'updatedAtIso': updatedAtIso,
      };

  factory StorageSettings.fromJson(Map<String, dynamic> json) => StorageSettings(
        storageQuotaMb: (json['storageQuotaMb'] as num?)?.toInt() ?? 500,
        storageUsedMb: (json['storageUsedMb'] as num?)?.toDouble() ?? 0.0,
        lastQuotaUpdateIso: json['lastQuotaUpdateIso']?.toString(),
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class StoragePaymentRequest {
  final String id;
  final String storeId;
  final String storeName;
  final String ownerName;
  final int requestedQuotaMb;
  final double amountPhp;
  final String paymentMethod;
  final String referenceNumber;
  final String status; // 'pending', 'approved', 'rejected'
  final String createdAtIso;
  final String? reviewedAtIso;
  final String? reviewedBy;
  final String updatedAtIso;

  StoragePaymentRequest({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.ownerName,
    required this.requestedQuotaMb,
    required this.amountPhp,
    required this.paymentMethod,
    required this.referenceNumber,
    this.status = 'pending',
    required this.createdAtIso,
    this.reviewedAtIso,
    this.reviewedBy,
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? createdAtIso;

  StoragePaymentRequest copyWith({
    String? id,
    String? storeId,
    String? storeName,
    String? ownerName,
    int? requestedQuotaMb,
    double? amountPhp,
    String? paymentMethod,
    String? referenceNumber,
    String? status,
    String? createdAtIso,
    String? reviewedAtIso,
    String? reviewedBy,
    String? updatedAtIso,
  }) {
    return StoragePaymentRequest(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      storeName: storeName ?? this.storeName,
      ownerName: ownerName ?? this.ownerName,
      requestedQuotaMb: requestedQuotaMb ?? this.requestedQuotaMb,
      amountPhp: amountPhp ?? this.amountPhp,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      status: status ?? this.status,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      reviewedAtIso: reviewedAtIso ?? this.reviewedAtIso,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'storeId': storeId,
        'storeName': storeName,
        'ownerName': ownerName,
        'requestedQuotaMb': requestedQuotaMb,
        'amountPhp': amountPhp,
        'paymentMethod': paymentMethod,
        'referenceNumber': referenceNumber,
        'status': status,
        'createdAtIso': createdAtIso,
        'reviewedAtIso': reviewedAtIso,
        'reviewedBy': reviewedBy,
        'updatedAtIso': updatedAtIso,
      };

  factory StoragePaymentRequest.fromJson(Map<String, dynamic> json) => StoragePaymentRequest(
        id: json['id']?.toString() ?? '',
        storeId: json['storeId']?.toString() ?? 'default',
        storeName: json['storeName']?.toString() ?? 'Store',
        ownerName: json['ownerName']?.toString() ?? '',
        requestedQuotaMb: (json['requestedQuotaMb'] as num?)?.toInt() ?? 500,
        amountPhp: (json['amountPhp'] as num?)?.toDouble() ?? 0.0,
        paymentMethod: json['paymentMethod']?.toString() ?? 'GCash',
        referenceNumber: json['referenceNumber']?.toString() ?? '',
        status: json['status']?.toString() ?? 'pending',
        createdAtIso: json['createdAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        reviewedAtIso: json['reviewedAtIso']?.toString(),
        reviewedBy: json['reviewedBy']?.toString(),
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class GeneratedLicense {
  final String key;
  final String label;
  final String storeName;
  final String storeId;
  final int durationDays;
  final String createdAtIso;
  final String expiresAtIso;
  final String? redeemedByUsername;
  final String? redeemedAtIso;
  final String updatedAtIso;

  GeneratedLicense({
    required this.key,
    required this.label,
    required this.storeName,
    required this.storeId,
    required this.durationDays,
    required this.createdAtIso,
    required this.expiresAtIso,
    this.redeemedByUsername,
    this.redeemedAtIso,
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? createdAtIso;

  bool get isRedeemed => redeemedByUsername != null && redeemedByUsername!.isNotEmpty;

  bool get isExpired {
    final dt = DateTime.tryParse(expiresAtIso);
    if (dt == null) return false;
    return DateTime.now().isAfter(dt);
  }

  GeneratedLicense copyWith({
    String? key,
    String? label,
    String? storeName,
    String? storeId,
    int? durationDays,
    String? createdAtIso,
    String? expiresAtIso,
    String? redeemedByUsername,
    String? redeemedAtIso,
    String? updatedAtIso,
  }) {
    return GeneratedLicense(
      key: key ?? this.key,
      label: label ?? this.label,
      storeName: storeName ?? this.storeName,
      storeId: storeId ?? this.storeId,
      durationDays: durationDays ?? this.durationDays,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      expiresAtIso: expiresAtIso ?? this.expiresAtIso,
      redeemedByUsername: redeemedByUsername ?? this.redeemedByUsername,
      redeemedAtIso: redeemedAtIso ?? this.redeemedAtIso,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
        'storeName': storeName,
        'storeId': storeId,
        'durationDays': durationDays,
        'createdAtIso': createdAtIso,
        'expiresAtIso': expiresAtIso,
        'redeemedByUsername': redeemedByUsername,
        'redeemedAtIso': redeemedAtIso,
        'updatedAtIso': updatedAtIso,
      };

  factory GeneratedLicense.fromJson(Map<String, dynamic> json) => GeneratedLicense(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        storeName: json['storeName']?.toString() ?? '',
        storeId: json['storeId']?.toString() ?? 'default',
        durationDays: (json['durationDays'] as num?)?.toInt() ?? 30,
        createdAtIso: json['createdAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        expiresAtIso: json['expiresAtIso']?.toString() ?? DateTime.now().toIso8601String(),
        redeemedByUsername: json['redeemedByUsername']?.toString(),
        redeemedAtIso: json['redeemedAtIso']?.toString(),
        updatedAtIso: json['updatedAtIso']?.toString(),
      );
}

class AppState extends ChangeNotifier {
  static const String _storageKey = 'zirtech_pos_state_v2';
  static const String _legacyStorageKey = 'zirtech_pos_state_v1';
  static const String _salesJournalFile = 'sales.jsonl';
  static const String _salesAckFile = 'sales_ack.json';
  static const String _snapshotFile = 'pos_snapshot.json';

  final String superAdminPasscode;

  AppState({
    this.superAdminPasscode = const String.fromEnvironment(
      'ZIRTECH_SUPER_ADMIN_PASSCODE',
      defaultValue: 'zirtech2026',
    ),
  }) {
    _init();
  }

  String currentStoreId = 'default';
  List<StoreLocation> stores = [
    StoreLocation(
      id: 'default',
      name: 'Zirtech Main Branch',
      address: 'Quezon City, Metro Manila',
      phone: '+63 900 000 0000',
      tin: '000-000-000-000',
    ),
  ];

  bool isSuperAdminAuthenticated = false;
  String? activeStoreOwnerUsername;
  List<StoreOwnerAccount> storeOwners = [];
  List<GeneratedLicense> generatedLicenses = [];
  List<StoragePaymentRequest> storagePaymentRequests = [];
  StorageSettings storageSettings = StorageSettings();

  UserAccount? currentUser;
  List<UserAccount> users = [
    UserAccount(id: 'u1', name: 'Admin', pin: '1234', role: StaffRole.admin, storeId: 'default'),
    UserAccount(id: 'u2', name: 'Manager', pin: '2222', role: StaffRole.manager, storeId: 'default'),
    UserAccount(id: 'u3', name: 'Cashier', pin: '1111', role: StaffRole.cashier, storeId: 'default'),
  ];

  String? activeLicenseKey;
  DateTime? licenseExpiresAt;

  double taxRate = 0.0;
  bool taxInclusive = false;
  double manualDiscount = 0.0;
  String? appliedDiscountCode;
  String searchQuery = '';
  String selectedCategory = 'All';

  List<DiscountRule> discountRules = [
    const DiscountRule(
      id: 'd1',
      code: 'VIP10',
      label: '10% VIP Discount',
      isPercentage: true,
      value: 10,
      active: true,
    ),
    const DiscountRule(
      id: 'd2',
      code: 'SAVE50',
      label: '₱50 Off Order',
      isPercentage: false,
      value: 50,
      active: true,
    ),
  ];

  List<Product> products = [
    Product(
      id: 'p1',
      name: 'Espresso Shot',
      category: 'Beverages',
      price: 95.0,
      cost: 28.0,
      stock: 100.0,
      unit: 'cup',
      sku: 'BEV-ESP',
      barcode: '8901000000011',
      icon: Icons.local_cafe_rounded,
      storeId: 'default',
    ),
    Product(
      id: 'p2',
      name: 'Club Sandwich',
      category: 'Meals',
      price: 185.0,
      cost: 75.0,
      stock: 40.0,
      unit: 'serving',
      sku: 'ML-CLB',
      barcode: '8901000000028',
      icon: Icons.restaurant_rounded,
      storeId: 'default',
    ),
  ];

  List<CartItem> cart = [];
  List<Customer> customers = [
    Customer(id: 'c1', name: 'Walk-in Guest', phone: '', points: 0, totalSpent: 0, storeId: 'default'),
  ];
  Customer? selectedCustomer;

  List<SaleRecord> sales = [];
  List<ParkedCart> parkedCarts = [];
  List<KitchenTicket> kitchenTickets = [];
  List<ShiftSession> shifts = [];
  List<StockAdjustment> stockAdjustments = [];
  List<PurchaseOrder> purchaseOrders = [];

  List<PrinterDevice> printers = [
    const PrinterDevice(
      id: 'pr1',
      name: 'Main Thermal Printer',
      connectionType: 'bluetooth',
      address: '00:11:22:33:44:55',
      paperWidthMm: 80,
      role: 'both',
      enabled: true,
    ),
  ];

  IntegrationSettings integrations = const IntegrationSettings();

  String scaleIp = '';
  int scalePort = 80;
  Esp32ScaleReading scaleReading = Esp32ScaleReading(
    weightKg: 0.0,
    stable: false,
    connected: false,
    updatedAtIso: DateTime.now().toIso8601String(),
  );

  bool isSyncingCloud = false;
  String? lastCloudSyncIso;
  String? lastCloudSyncError;

  final List> _pendingOutbox = [];
  final Map<String, Map<String, dynamic>> _pendingOutboxIndex = {};
  final List<StreamSubscription<QuerySnapshot>>> _purchasingSubs = [];
  final Set<String> _acknowledgedSaleIds = {};

  Esp32ScaleClient? _scaleClient;
  Timer? _outboxTimer;
  Timer? _replayTimer;
  Timer? _snapshotDebounceTimer;
  DateTime? _nextOutboxRetryAt;
  int _outboxBackoffSeconds = 10;
  bool _isFlushingOutbox = false;
  bool _isDisposed = false;
  bool _isHydrating = false;

  void notifyUiOnly() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  void notifyPersistent() {
    if (_isDisposed) return;
    super.notifyListeners();
    if (!_isHydrating) {
      unawaited(saveLocalSnapshot());
      _scheduleCloudSnapshotSync();
    }
  }

  @override
  void notifyListeners() {
    notifyPersistent();
  }

  String _outboxKey(String collection, String docId) => '$collection::$docId';

  bool _hasPendingWrite(String collection, String docId) {
    return _pendingOutboxIndex.containsKey(_outboxKey(collection, docId));
  }

  void _scheduleCloudSnapshotSync() {
    _snapshotDebounceTimer?.cancel();
    _snapshotDebounceTimer = Timer(const Duration(seconds: 3), () {
      if (_isDisposed) return;
      unawaited(_syncSnapshotToFirestore());
    });
  }

  List<Product> get storeProducts =>
      products.where((p) => p.storeId == currentStoreId || p.storeId == 'default').toList();

  List<SaleRecord> get storeSales =>
      sales.where((s) => s.storeId == currentStoreId || s.storeId == 'default').toList();

  List<Customer> get storeCustomers =>
      customers.where((c) => c.storeId == currentStoreId || c.storeId == 'default').toList();

  List<ShiftSession> get storeShifts =>
      shifts.where((sh) => sh.storeId == currentStoreId || sh.storeId == 'default').toList();

  ShiftSession? get currentOpenShift {
    for (final s in storeShifts) {
      if (s.isOpen) return s;
    }
    return null;
  }

  double get subtotal => cart.fold<double>(0.0, (sum, item) => sum + item.lineTotal);

  double get discountAmount {
    double ruleDiscount = 0.0;
    if (appliedDiscountCode != null) {
      final codeUpper = appliedDiscountCode!.toUpperCase();
      for (final d in discountRules) {
        if (d.active && d.code.toUpperCase() == codeUpper) {
          ruleDiscount = d.isPercentage ? subtotal * (d.value / 100.0) : d.value;
          break;
        }
      }
    }
    final combined = ruleDiscount + manualDiscount;
    return combined > subtotal ? subtotal : (combined < 0.0 ? 0.0 : combined);
  }

  double get taxableAmount => (subtotal - discountAmount).clamp(0.0, double.infinity);

  double get taxAmount {
    if (taxRate <= 0.0) return 0.0;
    if (taxInclusive) {
      return taxableAmount - (taxableAmount / (1.0 + taxRate));
    }
    return taxableAmount * taxRate;
  }

  double get grandTotal {
    if (taxInclusive) return taxableAmount;
    return taxableAmount + taxAmount;
  }

  Future<void> _init() async {
    _isHydrating = true;
    await loadLocalState();
    _isHydrating = false;

    _outboxTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (_isDisposed) return;
      unawaited(flushOutbox());
    });

    _replayTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_isDisposed) return;
      unawaited(_replayUnacknowledgedLocalSales());
    });

    _syncPurchasingListeners();
    if (scaleIp.trim().isNotEmpty) {
      configureScaleConnection(ip: scaleIp, port: scalePort, notify: false);
    }
    notifyUiOnly();
  }

  Future<Directory?> _getAppDocDir() async {
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return null;
    }
  }

  Future<void> loadLocalState() async {
    final prefs = await SharedPreferences.getInstance();
    final dir = await _getAppDocDir();
    String? rawJson;

    if (dir != null) {
      final snapFile = File('${dir.path}/$_snapshotFile');
      if (await snapFile.exists()) {
        rawJson = await snapFile.readAsString();
      }
    }

    rawJson ??= prefs.getString(_storageKey) ?? prefs.getString(_legacyStorageKey);

    if (rawJson != null && rawJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          _applyDecodedState(Map<String, dynamic>.from(decoded));
        }
      } catch (e) {
        lastCloudSyncError = 'Local snapshot parse error: $e';
      }
    }

    if (dir != null) {
      final ackFile = File('${dir.path}/$_salesAckFile');
      if (await ackFile.exists()) {
        try {
          final ackDecoded = jsonDecode(await ackFile.readAsString());
          if (ackDecoded is List) {
            _acknowledgedSaleIds
              ..clear()
              ..addAll(ackDecoded.map((e) => e.toString()));
          }
        } catch (_) {}
      }

      final journalFile = File('${dir.path}/$_salesJournalFile');
      if (await journalFile.exists()) {
        try {
          final lines = await journalFile.readAsLines();
          for (final line in lines) {
            if (line.trim().isEmpty) continue;
            final entry = jsonDecode(line);
            if (entry is Map) {
              final sale = SaleRecord.fromJson(Map<String, dynamic>.from(entry));
              if (sale.id.isNotEmpty && !sales.any((s) => s.id == sale.id)) {
                sales.add(sale);
              }
            }
          }
        } catch (_) {}
      }
    }
  }

  void _applyDecodedState(Map<String, dynamic> map) {
    currentStoreId = map['currentStoreId']?.toString() ?? currentStoreId;
    activeStoreOwnerUsername = map['activeStoreOwnerUsername']?.toString();
    activeLicenseKey = map['activeLicenseKey']?.toString();
    final expStr = map['licenseExpiresAt']?.toString();
    licenseExpiresAt = expStr != null ? DateTime.tryParse(expStr) : null;

    taxRate = (map['taxRate'] as num?)?.toDouble() ?? taxRate;
    taxInclusive = map['taxInclusive'] as bool? ?? taxInclusive;
    manualDiscount = (map['manualDiscount'] as num?)?.toDouble() ?? manualDiscount;
    appliedDiscountCode = map['appliedDiscountCode']?.toString();
    scaleIp = map['scaleIp']?.toString() ?? scaleIp;
    scalePort = (map['scalePort'] as num?)?.toInt() ?? scalePort;

    if (map['stores'] is List) {
      final parsed = (map['stores'] as List)
          .whereType()
          .map((m) => StoreLocation.fromJson(Map<String, dynamic>.from(m)))
          .where((s) => s.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) stores = parsed;
    }

    if (map['storeOwners'] is List) {
      storeOwners = (map['storeOwners'] as List)
          .whereType()
          .map((m) => StoreOwnerAccount.fromJson(Map<String, dynamic>.from(m)))
          .where((o) => o.id.isNotEmpty)
          .toList();
    }

    if (map['users'] is List) {
      final parsed = (map['users'] as List)
          .whereType()
          .map((m) => UserAccount.fromJson(Map<String, dynamic>.from(m)))
          .where((u) => u.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) users = parsed;
    }

    if (map['products'] is List) {
      final parsed = (map['products'] as List)
          .whereType()
          .map((m) => Product.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) products = parsed;
    }

    if (map['customers'] is List) {
      final parsed = (map['customers'] as List)
          .whereType()
          .map((m) => Customer.fromJson(Map<String, dynamic>.from(m)))
          .where((c) => c.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) customers = parsed;
    }

    if (map['discountRules'] is List) {
      final parsed = (map['discountRules'] as List)
          .whereType()
          .map((m) => DiscountRule.fromJson(Map<String, dynamic>.from(m)))
          .where((d) => d.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) discountRules = parsed;
    }

    if (map['sales'] is List) {
      sales = (map['sales'] as List)
          .whereType()
          .map((m) => SaleRecord.fromJson(Map<String, dynamic>.from(m)))
          .where((s) => s.id.isNotEmpty)
          .toList();
    }

    if (map['parkedCarts'] is List) {
      parkedCarts = (map['parkedCarts'] as List)
          .whereType()
          .map((m) => ParkedCart.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.id.isNotEmpty)
          .toList();
    }

    if (map['kitchenTickets'] is List) {
      kitchenTickets = (map['kitchenTickets'] as List)
          .whereType()
          .map((m) => KitchenTicket.fromJson(Map<String, dynamic>.from(m)))
          .where((k) => k.id.isNotEmpty)
          .toList();
    }

    if (map['shifts'] is List) {
      shifts = (map['shifts'] as List)
          .whereType()
          .map((m) => ShiftSession.fromJson(Map<String, dynamic>.from(m)))
          .where((sh) => sh.id.isNotEmpty)
          .toList();
    }

    if (map['stockAdjustments'] is List) {
      stockAdjustments = (map['stockAdjustments'] as List)
          .whereType()
          .map((m) => StockAdjustment.fromJson(Map<String, dynamic>.from(m)))
          .where((a) => a.id.isNotEmpty)
          .toList();
    }

    if (map['purchaseOrders'] is List) {
      purchaseOrders = (map['purchaseOrders'] as List)
          .whereType()
          .map((m) => PurchaseOrder.fromJson(Map<String, dynamic>.from(m)))
          .where((po) => po.id.isNotEmpty)
          .toList();
    }

    if (map['printers'] is List) {
      final parsed = (map['printers'] as List)
          .whereType()
          .map((m) => PrinterDevice.fromJson(Map<String, dynamic>.from(m)))
          .where((pr) => pr.id.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) printers = parsed;
    }

    if (map['generatedLicenses'] is List) {
      generatedLicenses = (map['generatedLicenses'] as List)
          .whereType()
          .map((m) => GeneratedLicense.fromJson(Map<String, dynamic>.from(m)))
          .where((l) => l.key.isNotEmpty)
          .toList();
    }

    if (map['storagePaymentRequests'] is List) {
      storagePaymentRequests = (map['storagePaymentRequests'] as List)
          .whereType()
          .map((m) => StoragePaymentRequest.fromJson(Map<String, dynamic>.from(m)))
          .where((r) => r.id.isNotEmpty)
          .toList();
    }

    if (map['integrations'] is Map) {
      integrations = IntegrationSettings.fromJson(
        Map<String, dynamic>.from(map['integrations'] as Map),
      );
    }

    if (map['storageSettings'] is Map) {
      storageSettings = StorageSettings.fromJson(
        Map<String, dynamic>.from(map['storageSettings'] as Map),
      );
    }

    _pendingOutbox.clear();
    _pendingOutboxIndex.clear();
    if (map['pendingOutbox'] is List) {
      for (final item in (map['pendingOutbox'] as List).whereType()) {
        final entry = Map<String, dynamic>.from(item);
        final col = entry['collection']?.toString() ?? '';
        final docId = entry['docId']?.toString() ?? '';
        if (col.isNotEmpty && docId.isNotEmpty) {
          final key = _outboxKey(col, docId);
          _pendingOutbox.add(entry);
          _pendingOutboxIndex[key] = entry;
        }
      }
    }
  }

  Map<String, dynamic> toSnapshotMap() => {
        'currentStoreId': currentStoreId,
        'activeStoreOwnerUsername': activeStoreOwnerUsername,
        'activeLicenseKey': activeLicenseKey,
        'licenseExpiresAt': licenseExpiresAt?.toIso8601String(),
        'taxRate': taxRate,
        'taxInclusive': taxInclusive,
        'manualDiscount': manualDiscount,
        'appliedDiscountCode': appliedDiscountCode,
        'scaleIp': scaleIp,
        'scalePort': scalePort,
        'stores': stores.map((s) => s.toJson()).toList(),
        'storeOwners': storeOwners.map((o) => o.toJson()).toList(),
        'users': users.map((u) => u.toJson()).toList(),
        'products': products.map((p) => p.toJson()).toList(),
        'customers': customers.map((c) => c.toJson()).toList(),
        'discountRules': discountRules.map((d) => d.toJson()).toList(),
        'sales': sales.map((s) => s.toJson()).toList(),
        'parkedCarts': parkedCarts.map((p) => p.toJson()).toList(),
        'kitchenTickets': kitchenTickets.map((k) => k.toJson()).toList(),
        'shifts': shifts.map((sh) => sh.toJson()).toList(),
        'stockAdjustments': stockAdjustments.map((a) => a.toJson()).toList(),
        'purchaseOrders': purchaseOrders.map((po) => po.toJson()).toList(),
        'printers': printers.map((pr) => pr.toJson()).toList(),
        'generatedLicenses': generatedLicenses.map((l) => l.toJson()).toList(),
        'storagePaymentRequests': storagePaymentRequests.map((r) => r.toJson()).toList(),
        'integrations': integrations.toJson(),
        'storageSettings': storageSettings.toJson(),
        'pendingOutbox': _pendingOutbox,
        'savedAtIso': DateTime.now().toIso8601String(),
      };

  Future<void> saveLocalSnapshot() async {
    if (_isDisposed) return;
    final raw = jsonEncode(toSnapshotMap());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, raw);

    final dir = await _getAppDocDir();
    if (dir != null) {
      final snapFile = File('${dir.path}/$_snapshotFile');
      await snapFile.writeAsString(raw, flush: true);
    }
  }

  Future<void> _appendSaleToJournal(SaleRecord sale) async {
    final dir = await _getAppDocDir();
    if (dir == null) return;
    final journalFile = File('${dir.path}/$_salesJournalFile');
    await journalFile.writeAsString('${jsonEncode(sale.toJson())}\n', mode: FileMode.append, flush: true);
  }

  Future<void> _markSaleAcknowledged(String saleId) async {
    if (saleId.isEmpty) return;
    _acknowledgedSaleIds.add(saleId);
    final dir = await _getAppDocDir();
    if (dir == null) return;
    final ackFile = File('${dir.path}/$_salesAckFile');
    await ackFile.writeAsString(jsonEncode(_acknowledgedSaleIds.toList()), flush: true);
  }

  void _enqueueFirestoreWrite(String collection, String docId, Map<String, dynamic> data) {
    if (collection.isEmpty || docId.isEmpty) return;
    final key = _outboxKey(collection, docId);
    final entry = <String, dynamic>{
      'collection': collection,
      'docId': docId,
      'data': Map<String, dynamic>.from(data),
      'queuedAtIso': DateTime.now().toIso8601String(),
    };
    final existing = _pendingOutboxIndex[key];
    if (existing != null) {
      existing['data'] = entry['data'];
      existing['queuedAtIso'] = entry['queuedAtIso'];
    } else {
      _pendingOutbox.add(entry);
      _pendingOutboxIndex[key] = entry;
    }
    unawaited(saveLocalSnapshot());
    unawaited(flushOutbox());
  }

  Future<void> flushOutbox({bool force = false}) async {
    if (_isDisposed || _isFlushingOutbox || _pendingOutbox.isEmpty) return;
    if (!force && _nextOutboxRetryAt != null && DateTime.now().isBefore(_nextOutboxRetryAt!)) {
      return;
    }

    _isFlushingOutbox = true;
    bool stateChanged = false;
    try {
      final firestore = FirebaseFirestore.instance;
      final snapshotQueue = List>.from(_pendingOutbox);

      for (final entry in snapshotQueue) {
        if (_isDisposed) break;
        final col = entry['collection']?.toString() ?? '';
        final docId = entry['docId']?.toString() ?? '';
        final rawData = entry['data'];
        if (col.isEmpty || docId.isEmpty || rawData is! Map) continue;

        final payload = Map<String, dynamic>.from(rawData);
        await firestore.collection(col).doc(docId).set(payload, SetOptions(merge: true));

        final key = _outboxKey(col, docId);
        _pendingOutbox.remove(entry);
        _pendingOutboxIndex.remove(key);
        stateChanged = true;

        if (col == 'sales') {
          await _markSaleAcknowledged(docId);
          final idx = sales.indexWhere((s) => s.id == docId);
          if (idx != -1 && !sales[idx].syncedToCloud) {
            sales[idx] = sales[idx].copyWith(syncedToCloud: true);
            stateChanged = true;
          }
        }
      }

      _nextOutboxRetryAt = null;
      _outboxBackoffSeconds = 10;
      lastCloudSyncIso = DateTime.now().toIso8601String();
      lastCloudSyncError = null;
    } catch (e) {
      lastCloudSyncError = e.toString();
      _nextOutboxRetryAt = DateTime.now().add(Duration(seconds: _outboxBackoffSeconds));
      _outboxBackoffSeconds = (_outboxBackoffSeconds * 2).clamp(10, 120);
    } finally {
      _isFlushingOutbox = false;
      if (stateChanged && !_isDisposed) {
        notifyPersistent();
      }
    }
  }

  Future<void> _replayUnacknowledgedLocalSales() async {
    if (_isDisposed) return;
    for (final sale in sales) {
      if (sale.id.isEmpty) continue;
      if (!sale.syncedToCloud && !_acknowledgedSaleIds.contains(sale.id)) {
        _enqueueFirestoreWrite('sales', sale.id, sale.toJson());
      }
    }
    await flushOutbox();
  }

  Future<void> _syncSnapshotToFirestore() async {
    if (_isDisposed || isSyncingCloud) return;
    isSyncingCloud = true;
    try {
      final firestore = FirebaseFirestore.instance;
      final payload = {
        'storeId': currentStoreId,
        'activeStoreOwnerUsername': activeStoreOwnerUsername,
        'taxRate': taxRate,
        'taxInclusive': taxInclusive,
        'integrations': integrations.toJson(),
        'storageSettings': storageSettings.toJson(),
        'updatedAtIso': DateTime.now().toIso8601String(),
      };
      await firestore
          .collection('pos_snapshots')
          .doc(currentStoreId)
          .set(payload, SetOptions(merge: true));
      lastCloudSyncIso = DateTime.now().toIso8601String();
      lastCloudSyncError = null;
    } catch (e) {
      lastCloudSyncError = e.toString();
    } finally {
      isSyncingCloud = false;
    }
  }

  void _syncPurchasingListeners() {
    for (final sub in _purchasingSubs) {
      unawaited(sub.cancel());
    }
    _purchasingSubs.clear();

    final firestore = FirebaseFirestore.instance;

    _purchasingSubs.add(
      firestore.collection('products').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final change in snap.docChanges) {
          final docId = change.doc.id;
          if (_hasPendingWrite('products', docId)) continue;
          final data = change.doc.data();
          if (data == null) continue;
          final remote = Product.fromJson({...data, 'id': data['id'] ?? docId});
          final idx = products.indexWhere((p) => p.id == remote.id);
          if (idx == -1) {
            products.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(products[idx].updatedAtIso)) {
            products[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );

    _purchasingSubs.add(
      firestore.collection('stores').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final doc in snap.docs) {
          final id = doc.id;
          if (_hasPendingWrite('stores', id)) continue;
          final remote = StoreLocation.fromJson({...doc.data(), 'id': doc.data()['id'] ?? id});
          final idx = stores.indexWhere((s) => s.id == remote.id);
          if (idx == -1) {
            stores.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(stores[idx].updatedAtIso)) {
            stores[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );

    _purchasingSubs.add(
      firestore.collection('customers').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final doc in snap.docs) {
          final id = doc.id;
          if (_hasPendingWrite('customers', id)) continue;
          final remote = Customer.fromJson({...doc.data(), 'id': doc.data()['id'] ?? id});
          final idx = customers.indexWhere((c) => c.id == remote.id);
          if (idx == -1) {
            customers.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(customers[idx].updatedAtIso)) {
            customers[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );

    _purchasingSubs.add(
      firestore.collection('shifts').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final doc in snap.docs) {
          final id = doc.id;
          if (_hasPendingWrite('shifts', id)) continue;
          final remote = ShiftSession.fromJson({...doc.data(), 'id': doc.data()['id'] ?? id});
          final idx = shifts.indexWhere((s) => s.id == remote.id);
          if (idx == -1) {
            shifts.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(shifts[idx].updatedAtIso)) {
            shifts[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );

    _purchasingSubs.add(
      firestore.collection('licenses').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final doc in snap.docs) {
          final key = doc.id;
          if (_hasPendingWrite('licenses', key)) continue;
          final remote = GeneratedLicense.fromJson({...doc.data(), 'key': doc.data()['key'] ?? key});
          final idx = generatedLicenses.indexWhere((l) => l.key == remote.key);
          if (idx == -1) {
            generatedLicenses.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(generatedLicenses[idx].updatedAtIso)) {
            generatedLicenses[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );

    _purchasingSubs.add(
      firestore.collection('storage_payment_requests').snapshots().listen((snap) {
        if (_isDisposed) return;
        bool changed = false;
        for (final doc in snap.docs) {
          final id = doc.id;
          if (_hasPendingWrite('storage_payment_requests', id)) continue;
          final remote = StoragePaymentRequest.fromJson({...doc.data(), 'id': doc.data()['id'] ?? id});
          final idx = storagePaymentRequests.indexWhere((r) => r.id == remote.id);
          if (idx == -1) {
            storagePaymentRequests.add(remote);
            changed = true;
          } else if (_parseEpochMs(remote.updatedAtIso) > _parseEpochMs(storagePaymentRequests[idx].updatedAtIso)) {
            storagePaymentRequests[idx] = remote;
            changed = true;
          }
        }
        if (changed) notifyUiOnly();
      }),
    );
  }

  void configureScaleConnection({
    required String ip,
    int port = 80,
    bool notify = true,
  }) {
    scaleIp = ip.trim();
    scalePort = port;
    _scaleClient?.stop();
    _scaleClient = null;

    if (scaleIp.isNotEmpty) {
      _scaleClient = Esp32ScaleClient(
        ip: scaleIp,
        port: scalePort,
        onUpdate: (reading) {
          if (_isDisposed) return;
          scaleReading = reading;
          notifyUiOnly();
        },
      )..start();
    } else {
      scaleReading = Esp32ScaleReading(
        weightKg: 0.0,
        stable: false,
        connected: false,
        updatedAtIso: DateTime.now().toIso8601String(),
      );
    }

    if (notify) {
      notifyPersistent();
    }
  }

  bool loginSuperAdmin(String passcode) {
    if (passcode == superAdminPasscode) {
      isSuperAdminAuthenticated = true;
      notifyUiOnly();
      return true;
    }
    return false;
  }

  void logoutSuperAdmin() {
    isSuperAdminAuthenticated = false;
    notifyUiOnly();
  }

  bool loginWithPin(String pin) {
    for (final u in users) {
      if (u.active && u.pin == pin.trim()) {
        currentUser = u;
        notifyUiOnly();
        return true;
      }
    }
    return false;
  }

  void logoutUser() {
    currentUser = null;
    notifyUiOnly();
  }

  void setSearchQuery(String query) {
    searchQuery = query;
    notifyUiOnly();
  }

  void setSelectedCategory(String category) {
    selectedCategory = category;
    notifyUiOnly();
  }

  void addToCart(
    Product product, {
    double quantity = 1.0,
    ProductVariant? variant,
    List<ModifierOption> modifiers = const [],
    String? note,
  }) {
    if (quantity <= 0) return;
    final newItem = CartItem(
      product: product,
      quantity: quantity,
      selectedVariant: variant,
      selectedModifiers: modifiers,
      note: note,
    );

    final idx = cart.indexWhere((c) => c.configurationKey == newItem.configurationKey);
    if (idx != -1) {
      cart[idx] = cart[idx].copyWith(quantity: cart[idx].quantity + quantity);
    } else {
      cart.add(newItem);
    }
    notifyUiOnly();
  }

  void updateCartQuantity(int index, double quantity) {
    if (index < 0 || index >= cart.length) return;
    if (quantity <= 0) {
      cart.removeAt(index);
    } else {
      cart[index] = cart[index].copyWith(quantity: quantity);
    }
    notifyUiOnly();
  }

  void clearCart() {
    cart.clear();
    manualDiscount = 0.0;
    appliedDiscountCode = null;
    selectedCustomer = null;
    notifyUiOnly();
  }

  void selectCustomer(Customer? customer) {
    selectedCustomer = customer;
    notifyUiOnly();
  }

  void applyDiscountCode(String? code) {
    appliedDiscountCode = (code == null || code.trim().isEmpty) ? null : code.trim().toUpperCase();
    notifyUiOnly();
  }

  void setManualDiscount(double amount) {
    manualDiscount = amount < 0 ? 0.0 : amount;
    notifyUiOnly();
  }

  void _deductStockForItems(List<CartItem> items) {
    for (final item in items) {
      if (item.product.isComposite && item.product.components.isNotEmpty) {
        for (final comp in item.product.components) {
          final compIdx = products.indexWhere((p) => p.id == comp.productId);
          if (compIdx != -1 && products[compIdx].trackInventory) {
            final nextStock = (products[compIdx].stock - (comp.quantity * item.quantity))
                .clamp(0.0, double.infinity);
            products[compIdx] = products[compIdx].copyWith(stock: nextStock);
            _enqueueFirestoreWrite('products', products[compIdx].id, products[compIdx].toJson());
          }
        }
      } else {
        final pIdx = products.indexWhere((p) => p.id == item.product.id);
        if (pIdx != -1 && products[pIdx].trackInventory) {
          final nextStock = (products[pIdx].stock - item.quantity).clamp(0.0, double.infinity);
          products[pIdx] = products[pIdx].copyWith(stock: nextStock);
          _enqueueFirestoreWrite('products', products[pIdx].id, products[pIdx].toJson());
        }
      }
    }
  }

  Future<SaleRecord> checkout({
    required String paymentMethod,
    List<PaymentSplit> splits = const [],
    double? amountTendered,
    bool createKitchenTicket = false,
    String? kitchenOrderLabel,
  }) async {
    final nowIso = DateTime.now().toIso8601String();
    final saleId = 'SALE-${DateTime.now().millisecondsSinceEpoch}';
    final sub = subtotal;
    final disc = discountAmount;
    final tax = taxAmount;
    final tot = grandTotal;
    final tendered = amountTendered ??
        (splits.isNotEmpty
            ? splits.fold<double>(0.0, (sum, s) => sum + s.amount)
            : tot);
    final change = (tendered - tot) > 0 ? (tendered - tot) : 0.0;

    final sale = SaleRecord(
      id: saleId,
      dateIso: nowIso,
      items: List<CartItem>.from(cart),
      subtotal: sub,
      discountAmount: disc,
      taxAmount: tax,
      total: tot,
      paymentMethod: paymentMethod,
      splits: splits,
      amountTendered: tendered,
      changeAmount: change,
      customerId: selectedCustomer?.id,
      customerName: selectedCustomer?.name,
      cashierName: currentUser?.name ?? 'Cashier',
      storeId: currentStoreId,
      syncedToCloud: false,
    );

    sales.insert(0, sale);
    _deductStockForItems(sale.items);

    if (selectedCustomer != null) {
      final cIdx = customers.indexWhere((c) => c.id == selectedCustomer!.id);
      if (cIdx != -1) {
        final earnedPoints = (tot / 100.0).floor();
        final updatedCustomer = customers[cIdx].copyWith(
          points: customers[cIdx].points + earnedPoints,
          totalSpent: customers[cIdx].totalSpent + tot,
        );
        customers[cIdx] = updatedCustomer;
        selectedCustomer = updatedCustomer;
        _enqueueFirestoreWrite('customers', updatedCustomer.id, updatedCustomer.toJson());
      }
    }

    if (createKitchenTicket) {
      final ticket = KitchenTicket(
        id: 'KDS-${DateTime.now().millisecondsSinceEpoch}',
        saleId: sale.id,
        orderLabel: kitchenOrderLabel?.trim().isNotEmpty == true
            ? kitchenOrderLabel!.trim()
            : sale.id,
        createdAtIso: nowIso,
        items: List<CartItem>.from(sale.items),
        status: 'queued',
        storeId: currentStoreId,
      );
      kitchenTickets.insert(0, ticket);
      _enqueueFirestoreWrite('kitchen_tickets', ticket.id, ticket.toJson());
    }

    await _appendSaleToJournal(sale);
    _enqueueFirestoreWrite('sales', sale.id, sale.toJson());

    cart.clear();
    manualDiscount = 0.0;
    appliedDiscountCode = null;
    selectedCustomer = null;

    notifyPersistent();
    return sale;
  }

  void refundSale(String saleId, {String reason = 'Customer return'}) {
    final idx = sales.indexWhere((s) => s.id == saleId);
    if (idx == -1 || sales[idx].refunded) return;
    final sale = sales[idx];
    final refundedSale = sale.copyWith(
      refunded: true,
      refundReason: reason,
      refundedAtIso: DateTime.now().toIso8601String(),
    );
    sales[idx] = refundedSale;

    for (final item in sale.items) {
      final pIdx = products.indexWhere((p) => p.id == item.product.id);
      if (pIdx != -1 && products[pIdx].trackInventory) {
        products[pIdx] = products[pIdx].copyWith(stock: products[pIdx].stock + item.quantity);
        _enqueueFirestoreWrite('products', products[pIdx].id, products[pIdx].toJson());
      }
    }

    _enqueueFirestoreWrite('sales', refundedSale.id, refundedSale.toJson());
    notifyPersistent();
  }

  void openShift(double openingFloat) {
    if (currentOpenShift != null) return;
    final shift = ShiftSession(
      id: 'SHF-${DateTime.now().millisecondsSinceEpoch}',
      openedAtIso: DateTime.now().toIso8601String(),
      openedBy: currentUser?.name ?? 'Cashier',
      openingFloat: openingFloat,
      storeId: currentStoreId,
    );
    shifts.insert(0, shift);
    _enqueueFirestoreWrite('shifts', shift.id, shift.toJson());
    notifyPersistent();
  }

  void closeShift(double countedCash) {
    final openShift = currentOpenShift;
    if (openShift == null) return;
    final idx = shifts.indexWhere((s) => s.id == openShift.id);
    if (idx == -1) return;

    final cashSales = storeSales
        .where((s) =>
            !s.refunded &&
            _parseEpochMs(s.dateIso) >= _parseEpochMs(openShift.openedAtIso) &&
            s.paymentMethod.toLowerCase() == 'cash')
        .fold<double>(0.0, (sum, s) => sum + s.total);

    final expected = openShift.openingFloat + cashSales + openShift.cashMovementsNet;
    final closed = openShift.copyWith(
      closedAtIso: DateTime.now().toIso8601String(),
      closedBy: currentUser?.name ?? 'Cashier',
      countedCash: countedCash,
      expectedCash: expected,
    );
    shifts[idx] = closed;
    _enqueueFirestoreWrite('shifts', closed.id, closed.toJson());
    notifyPersistent();
  }

  void upsertProduct(Product product) {
    final idx = products.indexWhere((p) => p.id == product.id);
    final updated = product.copyWith(updatedAtIso: DateTime.now().toIso8601String());
    if (idx == -1) {
      products.add(updated);
    } else {
      products[idx] = updated;
    }
    _enqueueFirestoreWrite('products', updated.id, updated.toJson());
    notifyPersistent();
  }

  void addStore(StoreLocation store) {
    final idx = stores.indexWhere((s) => s.id == store.id);
    final updated = store.copyWith(updatedAtIso: DateTime.now().toIso8601String());
    if (idx == -1) {
      stores.add(updated);
    } else {
      stores[idx] = updated;
    }
    _enqueueFirestoreWrite('stores', updated.id, updated.toJson());
    notifyPersistent();
  }

  void switchStore(String storeId) {
    if (storeId.trim().isEmpty || currentStoreId == storeId) return;
    currentStoreId = storeId;
    cart.clear();
    selectedCustomer = null;
    notifyPersistent();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _outboxTimer?.cancel();
    _replayTimer?.cancel();
    _snapshotDebounceTimer?.cancel();
    _scaleClient?.stop();
    for (final sub in _purchasingSubs) {
      unawaited(sub.cancel());
    }
    _purchasingSubs.clear();
    super.dispose();
  }
}
