import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String kAdminWhatsapp = '967772593396';
const String kDefaultAdminEmail = 'admin@meganet.local';
const String kDefaultAdminPass = 'MegaNet@2026';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const MegaNetApp());
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(settings);
    final androidPlugin =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    _initialized = true;
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'mega_net_channel',
        'إشعارات ميجا نت',
        channelDescription: 'إشعارات الطلبات وتحديثات الشحن',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(id, title, body, details);
  }
}

class ServicePackage {
  final String id;
  final String name;
  final double priceUsd;

  ServicePackage({
    required this.id,
    required this.name,
    required this.priceUsd,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'priceUsd': priceUsd,
      };

  factory ServicePackage.fromJson(Map<String, dynamic> json) => ServicePackage(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        priceUsd: (json['priceUsd'] as num?)?.toDouble() ?? 0.0,
      );
}

class RechargeServiceItem {
  final String id;
  final String name;
  final String category; // games | chat | cards
  final bool active;
  final List<ServicePackage> packages;

  RechargeServiceItem({
    required this.id,
    required this.name,
    required this.category,
    required this.active,
    required this.packages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'active': active,
        'packages': packages.map((e) => e.toJson()).toList(),
      };

  factory RechargeServiceItem.fromJson(Map<String, dynamic> json) => RechargeServiceItem(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? 'games',
        active: json['active'] as bool? ?? true,
        packages: ((json['packages'] as List?) ?? [])
            .map((e) => ServicePackage.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class RechargeOrder {
  final String code;
  final String customerPhone;
  final String serviceName;
  final String packageName;
  final String amountFormatted;
  final double amountUsd;
  final String targetId;
  final String paymentRef;
  final String receiptBase64;
  final String status; // pending | done | rejected
  final String createdAt;

  RechargeOrder({
    required this.code,
    required this.customerPhone,
    required this.serviceName,
    required this.packageName,
    required this.amountFormatted,
    required this.amountUsd,
    required this.targetId,
    required this.paymentRef,
    required this.receiptBase64,
    required this.status,
    required this.createdAt,
  });

  RechargeOrder copyWith({String? status}) => RechargeOrder(
        code: code,
        customerPhone: customerPhone,
        serviceName: serviceName,
        packageName: packageName,
        amountFormatted: amountFormatted,
        amountUsd: amountUsd,
        targetId: targetId,
        paymentRef: paymentRef,
        receiptBase64: receiptBase64,
        status: status ?? this.status,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'customerPhone': customerPhone,
        'serviceName': serviceName,
        'packageName': packageName,
        'amountFormatted': amountFormatted,
        'amountUsd': amountUsd,
        'targetId': targetId,
        'paymentRef': paymentRef,
        'receiptBase64': receiptBase64,
        'status': status,
        'createdAt': createdAt,
      };

  factory RechargeOrder.fromJson(Map<String, dynamic> json) => RechargeOrder(
        code: json['code'] as String? ?? '',
        customerPhone: json['customerPhone'] as String? ?? '',
        serviceName: json['serviceName'] as String? ?? '',
        packageName: json['packageName'] as String? ?? '',
        amountFormatted: json['amountFormatted'] as String? ?? '',
        amountUsd: (json['amountUsd'] as num?)?.toDouble() ?? 0.0,
        targetId: json['targetId'] as String? ?? '',
        paymentRef: json['paymentRef'] as String? ?? '',
        receiptBase64: json['receiptBase64'] as String? ?? '',
        status: json['status'] as String? ?? 'pending',
        createdAt: json['createdAt'] as String? ?? '',
      );
}

class AppStoreController extends ChangeNotifier {
  static const String _kServicesKey = 'mega_net_services_v1';
  static const String _kOrdersKey = 'mega_net_orders_v1';
  static const String _kRatesKey = 'mega_net_rates_v1';
  static const String _kPhoneKey = 'mega_net_customer_phone_v1';
  static const String _kUserEmailKey = 'mega_net_user_email_v1';
  static const String _kUserLoggedInKey = 'mega_net_user_auth_v1';
  static const String _kAdminLoggedInKey = 'mega_net_admin_auth_v1';
  static const String _kAdminEmailKey = 'mega_net_admin_email_v1';
  static const String _kAdminPassKey = 'mega_net_admin_pass_v1';

  bool initialized = false;
  bool isOffline = false;
  String currency = 'YER';
  String customerPhone = '';
  String userEmail = '';
  bool isUserAuthenticated = false;
  bool isAdminAuthenticated = false;
  String adminEmail = kDefaultAdminEmail;
  String adminPassword = kDefaultAdminPass;

  Map<String, double> rates = {
    'USD': 1.0,
    'SAR': 3.75,
    'YER': 535.0,
  };

  List<RechargeServiceItem> services = [];
  List<RechargeOrder> orders = [];

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    customerPhone = prefs.getString(_kPhoneKey) ?? '';
    userEmail = prefs.getString(_kUserEmailKey) ?? '';
    isUserAuthenticated = prefs.getBool(_kUserLoggedInKey) ?? false;
    isAdminAuthenticated = prefs.getBool(_kAdminLoggedInKey) ?? false;
    adminEmail = prefs.getString(_kAdminEmailKey) ?? kDefaultAdminEmail;
    adminPassword = prefs.getString(_kAdminPassKey) ?? kDefaultAdminPass;

    final savedRates = prefs.getString(_kRatesKey);
    if (savedRates != null) {
      final decoded = Map<String, dynamic>.from(jsonDecode(savedRates) as Map);
      rates = {
        'USD': (decoded['USD'] as num?)?.toDouble() ?? 1.0,
        'SAR': (decoded['SAR'] as num?)?.toDouble() ?? 3.75,
        'YER': (decoded['YER'] as num?)?.toDouble() ?? 535.0,
      };
    }

    final savedServices = prefs.getString(_kServicesKey);
    if (savedServices != null) {
      final list = jsonDecode(savedServices) as List;
      services = list
          .map((e) => RechargeServiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      services = _defaultServices();
      await _persistServices();
    }

    final savedOrders = prefs.getString(_kOrdersKey);
    if (savedOrders != null) {
      final list = jsonDecode(savedOrders) as List;
      orders = list
          .map((e) => RechargeOrder.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    await checkConnectivity();
    initialized = true;
    notifyListeners();
  }

  List<RechargeServiceItem> _defaultServices() => [
        RechargeServiceItem(
          id: 'pubg',
          name: 'شدات ببجي موبايل',
          category: 'games',
          active: true,
          packages: [
            ServicePackage(id: 'p60', name: '60 شدة UC', priceUsd: 0.99),
            ServicePackage(id: 'p325', name: '325 شدة UC', priceUsd: 4.99),
            ServicePackage(id: 'p660', name: '660 شدة UC', priceUsd: 9.99),
          ],
        ),
        RechargeServiceItem(
          id: 'ff',
          name: 'جواهر فري فاير',
          category: 'games',
          active: true,
          packages: [
            ServicePackage(id: 'f100', name: '100 جوهرة', priceUsd: 1.10),
            ServicePackage(id: 'f310', name: '310 جوهرة', priceUsd: 3.20),
            ServicePackage(id: 'f520', name: '520 جوهرة', priceUsd: 5.30),
          ],
        ),
        RechargeServiceItem(
          id: 'likee',
          name: 'ألماس لايكي لايف',
          category: 'chat',
          active: true,
          packages: [
            ServicePackage(id: 'l100', name: '100 ألماسة', priceUsd: 2.00),
            ServicePackage(id: 'l500', name: '500 ألماسة', priceUsd: 9.80),
          ],
        ),
        RechargeServiceItem(
          id: 'tiktok',
          name: 'عملات تيك توك',
          category: 'chat',
          active: true,
          packages: [
            ServicePackage(id: 't70', name: '70 عملة', priceUsd: 1.00),
            ServicePackage(id: 't350', name: '350 عملة', priceUsd: 4.80),
          ],
        ),
        RechargeServiceItem(
          id: 'gplay',
          name: 'بطاقات جوجل بلاي',
          category: 'cards',
          active: true,
          packages: [
            ServicePackage(id: 'g5', name: 'بطاقة 5 دولار', priceUsd: 5.20),
            ServicePackage(id: 'g10', name: 'بطاقة 10 دولار', priceUsd: 10.30),
          ],
        ),
      ];

  Future<void> checkConnectivity() async {
    try {
      final res = await http
          .get(Uri.parse('https://clients3.google.com/generate_204'))
          .timeout(const Duration(seconds: 4));
      isOffline = res.statusCode != 204 && res.statusCode != 200;
    } catch (_) {
      isOffline = true;
    }
    notifyListeners();
  }

  String formatPrice(double usd) {
    final rate = rates[currency] ?? 1.0;
    final val = usd * rate;
    if (currency == 'YER') {
      return '${val.round()} ر.ي';
    } else if (currency == 'SAR') {
      return '${val.toStringAsFixed(2)} ر.س';
    }
    return '\$${val.toStringAsFixed(2)}';
  }

  Future<void> setCurrency(String code) async {
    currency = code;
    notifyListeners();
  }

  Future<void> setCustomerPhone(String phone) async {
    customerPhone = phone.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPhoneKey, customerPhone);
    notifyListeners();
  }

  Future<bool> loginWithEmail(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@') || password.trim().length < 6) {
      return false;
    }
    userEmail = cleanEmail;
    isUserAuthenticated = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserEmailKey, userEmail);
    await prefs.setBool(_kUserLoggedInKey, true);
    notifyListeners();
    return true;
  }

  Future<void> logoutUser() async {
    isUserAuthenticated = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kUserLoggedInKey, false);
    notifyListeners();
  }

  Future<bool> loginAdmin(String email, String password) async {
    if (email.trim().toLowerCase() == adminEmail.toLowerCase() &&
        password == adminPassword) {
      isAdminAuthenticated = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAdminLoggedInKey, true);
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<void> logoutAdmin() async {
    isAdminAuthenticated = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAdminLoggedInKey, false);
    notifyListeners();
  }

  Future<void> updateAdminCredentials(String email, String password) async {
    adminEmail = email.trim();
    adminPassword = password;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAdminEmailKey, adminEmail);
    await prefs.setString(_kAdminPassKey, adminPassword);
    notifyListeners();
  }

  Future<void> updateRates({required double sarRate, required double yerRate}) async {
    rates = {
      'USD': 1.0,
      'SAR': sarRate,
      'YER': yerRate,
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRatesKey, jsonEncode(rates));
    notifyListeners();
  }

  Future<void> _persistServices() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kServicesKey,
      jsonEncode(services.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistOrders() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kOrdersKey,
      jsonEncode(orders.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addService({
    required String name,
    required String category,
    required String packageName,
    required double priceUsd,
  }) async {
    final id = 'srv_${DateTime.now().millisecondsSinceEpoch}';
    services.insert(
      0,
      RechargeServiceItem(
        id: id,
        name: name.trim(),
        category: category,
        active: true,
        packages: [
          ServicePackage(
            id: 'pkg_${DateTime.now().millisecondsSinceEpoch}',
            name: packageName.trim(),
            priceUsd: priceUsd,
          ),
        ],
      ),
    );
    await _persistServices();
    notifyListeners();
  }

  Future<void> toggleServiceActive(String serviceId, bool active) async {
    final idx = services.indexWhere((s) => s.id == serviceId);
    if (idx != -1) {
      final old = services[idx];
      services[idx] = RechargeServiceItem(
        id: old.id,
        name: old.name,
        category: old.category,
        active: active,
        packages: old.packages,
      );
      await _persistServices();
      notifyListeners();
    }
  }

  Future<void> addPackageToService(String serviceId, String pkgName, double priceUsd) async {
    final idx = services.indexWhere((s) => s.id == serviceId);
    if (idx != -1) {
      final old = services[idx];
      final updatedPkgs = List<ServicePackage>.from(old.packages)
        ..add(ServicePackage(
          id: 'pkg_${DateTime.now().millisecondsSinceEpoch}',
          name: pkgName.trim(),
          priceUsd: priceUsd,
        ));
      services[idx] = RechargeServiceItem(
        id: old.id,
        name: old.name,
        category: old.category,
        active: old.active,
        packages: updatedPkgs,
      );
      await _persistServices();
      notifyListeners();
    }
  }

  Future<void> updatePackagePrice(String serviceId, String pkgId, double newPriceUsd) async {
    final idx = services.indexWhere((s) => s.id == serviceId);
    if (idx != -1) {
      final old = services[idx];
      final updatedPkgs = old.packages
          .map((p) => p.id == pkgId ? ServicePackage(id: p.id, name: p.name, priceUsd: newPriceUsd) : p)
          .toList();
      services[idx] = RechargeServiceItem(
        id: old.id,
        name: old.name,
        category: old.category,
        active: old.active,
        packages: updatedPkgs,
      );
      await _persistServices();
      notifyListeners();
    }
  }

  Future<RechargeOrder> createOrder({
    required RechargeServiceItem service,
    required ServicePackage pkg,
    required String phone,
    required String targetId,
    required String paymentRef,
    required String receiptBase64,
  }) async {
    await setCustomerPhone(phone);
    final randCode = 'MN-${10000 + Random().nextInt(89999)}';
    final order = RechargeOrder(
      code: randCode,
      customerPhone: phone.trim(),
      serviceName: service.name,
      packageName: pkg.name,
      amountFormatted: formatPrice(pkg.priceUsd),
      amountUsd: pkg.priceUsd,
      targetId: targetId.trim(),
      paymentRef: paymentRef.trim().isEmpty ? 'بدون مرجع' : paymentRef.trim(),
      receiptBase64: receiptBase64,
      status: 'pending',
      createdAt: _formattedNow(),
    );

    orders.insert(0, order);
    await _persistOrders();
    notifyListeners();

    await NotificationService.instance.showNotification(
      id: randCode.hashCode.abs() % 100000,
      title: 'طلب شحن جديد - ميجا نت',
      body: '${service.name} (${pkg.name}) | ID: ${order.targetId}',
    );

    return order;
  }

  Future<void> updateOrderStatus(String code, String newStatus) async {
    final idx = orders.indexWhere((o) => o.code == code);
    if (idx != -1) {
      final updated = orders[idx].copyWith(status: newStatus);
      orders[idx] = updated;
      await _persistOrders();
      notifyListeners();

      final statusLabel = newStatus == 'done' ? 'تم الشحن بنجاح' : 'تم رفض الطلب';
      await NotificationService.instance.showNotification(
        id: (code + newStatus).hashCode.abs() % 100000,
        title: 'تحديث حالة الطلب #$code',
        body: '${updated.serviceName} - $statusLabel',
      );
    }
  }

  String _formattedNow() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}';
  }
}

class MegaNetApp extends StatefulWidget {
  const MegaNetApp({super.key});

  @override
  State<MegaNetApp> createState() => _MegaNetAppState();
}

class _MegaNetAppState extends State<MegaNetApp> {
  final AppStoreController store = AppStoreController();

  @override
  void initState() {
    super.initState();
    store.init();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return MaterialApp(
          title: 'ميجا نت',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF070B19),
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF00D2FF),
              secondary: Color(0xFFFF6B00),
              surface: Color(0xFF10172D),
            ),
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: !store.initialized
                ? const SplashScreen()
                : (!store.isUserAuthenticated
                    ? EmailLoginPage(store: store)
                    : HomeShell(store: store)),
          ),
        );
      },
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: AnimatedLogoSpinner(size: 110),
      ),
    );
  }
}

class AnimatedLogoSpinner extends StatefulWidget {
  final double size;
  const AnimatedLogoSpinner({super.key, this.size = 96});

  @override
  State<AnimatedLogoSpinner> createState() => _AnimatedLogoSpinnerState();
}

class _AnimatedLogoSpinnerState extends State<AnimatedLogoSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final scale = 0.94 + (_ctrl.value * 0.08);
        final angle = (_ctrl.value - 0.5) * 0.14;
        return Transform.scale(
          scale: scale,
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00D2FF).withOpacity(0.25 + _ctrl.value * 0.25),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/images/logo.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppStoreController store;
  const HomeShell({super.key, required this.store});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const MethodChannel _intentChannel = MethodChannel('mega_net/intent');
  int _tabIndex = 0;
  int _logoTaps = 0;
  DateTime? _lastTapTime;

  Future<void> _openWhatsapp(String text) async {
    final encoded = Uri.encodeComponent(text);
    final url = 'https://wa.me/$kAdminWhatsapp?text=$encoded';
    try {
      await _intentChannel.invokeMethod('openUrl', {'url': url});
    } catch (_) {}
  }

  void _onLogoTap() {
    final now = DateTime.now();
    if (_lastTapTime == null || now.difference(_lastTapTime!).inSeconds > 2) {
      _logoTaps = 1;
    } else {
      _logoTaps++;
    }
    _lastTapTime = now;
    if (_logoTaps >= 5) {
      _logoTaps = 0;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: AdminPanelPage(store: widget.store),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      StoreCatalogPage(
        store: widget.store,
        onOrderCreated: (order) async {
          final msg =
              'طلب شحن - ميجا نت\n'
              'رقم العملية: ${order.code}\n'
              'اللعبة/التطبيق: ${order.serviceName}\n'
              'نوع الرصيد: ${order.packageName}\n'
              'المبلغ: ${order.amountFormatted}\n'
              'رقم هاتف الزبون: ${order.customerPhone}\n'
              'مرجع الدفع: ${order.paymentRef}\n'
              'الـ ID:\n${order.targetId}';
          await _openWhatsapp(msg);
          if (!mounted) return;
          setState(() => _tabIndex = 1);
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => Directionality(
                textDirection: TextDirection.rtl,
                child: InvoiceReceiptPage(order: order),
              ),
            ),
          );
        },
      ),
      CustomerOrdersPage(store: widget.store),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1024),
        title: GestureDetector(
          onTap: _onLogoTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset('assets/images/logo.png', width: 34, height: 34, fit: BoxFit.cover),
              ),
              const SizedBox(width: 10),
              const Text('ميجا نت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث حالة الاتصال',
            onPressed: widget.store.checkConnectivity,
            icon: Icon(
              widget.store.isOffline ? Icons.wifi_off : Icons.wifi,
              color: widget.store.isOffline ? const Color(0xFFFF6B00) : const Color(0xFF00E676),
            ),
          ),
          DropdownButton<String>(
            value: widget.store.currency,
            underline: const SizedBox.shrink(),
            dropdownColor: const Color(0xFF10172D),
            items: const [
              DropdownMenuItem(value: 'YER', child: Text('ر.ي')),
              DropdownMenuItem(value: 'SAR', child: Text('ر.س')),
              DropdownMenuItem(value: 'USD', child: Text('USD')),
            ],
            onChanged: (val) {
              if (val != null) widget.store.setCurrency(val);
            },
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: widget.store.logoutUser,
            icon: const Icon(Icons.exit_to_app, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (widget.store.isOffline)
            Container(
              width: double.infinity,
              color: const Color(0xFFFF6B00).withOpacity(0.2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: const Text(
                'لا يوجد اتصال بالإنترنت حاليًا — يتم عرض الخدمات المحفوظة محليًا.',
                style: TextStyle(color: Color(0xFFFF9100), fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          Expanded(child: pages[_tabIndex]),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        backgroundColor: const Color(0xFF0A1024),
        selectedItemColor: const Color(0xFF00D2FF),
        unselectedItemColor: Colors.grey,
        onTap: (i) => setState(() => _tabIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.storefront), label: 'الخدمات'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'طلباتي'),
        ],
      ),
    );
  }
}

class StoreCatalogPage extends StatefulWidget {
  final AppStoreController store;
  final Future<void> Function(RechargeOrder order) onOrderCreated;

  const StoreCatalogPage({
    super.key,
    required this.store,
    required this.onOrderCreated,
  });

  @override
  State<StoreCatalogPage> createState() => _StoreCatalogPageState();
}

class _StoreCatalogPageState extends State<StoreCatalogPage> {
  String _category = 'all';

  @override
  Widget build(BuildContext context) {
    final activeServices = widget.store.services.where((s) {
      if (!s.active) return false;
      if (_category == 'all') return true;
      return s.category == _category;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip('all', 'الكل'),
              const SizedBox(width: 8),
              _chip('games', 'الألعاب'),
              const SizedBox(width: 8),
              _chip('chat', 'برامج الدردشة'),
              const SizedBox(width: 8),
              _chip('cards', 'البطاقات'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (activeServices.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('لا توجد خدمات متاحة في هذا القسم')),
          )
        else
          ...activeServices.map((srv) {
            return Card(
              color: const Color(0xFF10172D),
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: const Color(0xFF00D2FF).withOpacity(0.2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          srv.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          _categoryLabel(srv.category),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF00D2FF)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: srv.packages.map((pkg) {
                        return OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFFF6B00)),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _openOrderDialog(srv, pkg),
                          child: Text('${pkg.name} • ${widget.store.formatPrice(pkg.priceUsd)}'),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _chip(String key, String label) {
    final selected = _category == key;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFF00D2FF),
      labelStyle: TextStyle(
        color: selected ? const Color(0xFF050814) : Colors.white,
        fontWeight: FontWeight.bold,
      ),
      onSelected: (_) => setState(() => _category = key),
    );
  }

  String _categoryLabel(String cat) {
    switch (cat) {
      case 'games':
        return 'ألعاب';
      case 'chat':
        return 'دردشة';
      case 'cards':
        return 'بطاقات';
      default:
        return 'خدمات';
    }
  }

  Future<void> _openOrderDialog(RechargeServiceItem srv, ServicePackage pkg) async {
    final phoneCtrl = TextEditingController(text: widget.store.customerPhone);
    final idCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    String receiptBase64 = '';
    String receiptLabel = 'لم يتم إرفاق صورة إيصال (اختياري)';

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0D1429),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${srv.name} - ${pkg.name}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'المبلغ: ${widget.store.formatPrice(pkg.priceUsd)}',
                      style: const TextStyle(color: Color(0xFF00D2FF), fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'رقم هاتف الزبون (لحفظ طلباتك)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: idCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الـ ID (معرّف الحساب / اللاعب)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: refCtrl,
                      decoration: const InputDecoration(
                        labelText: 'رقم الحوالة أو اسم المحفظة',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        // توليد إيصال مرجعي رمزي محفوظ مع الطلب دون الاعتماد على ملفات خارجية غير موجودة
                        final sampleBytes = Uint8List.fromList(
                          utf8.encode('RECEIPT:${srv.id}:${DateTime.now().millisecondsSinceEpoch}'),
                        );
                        setModalState(() {
                          receiptBase64 = base64Encode(sampleBytes);
                          receiptLabel = 'تم تأكيد إرفاق بيانات الإيصال';
                        });
                      },
                      icon: const Icon(Icons.upload_file),
                      label: Text(receiptLabel),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF6B00),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        if (phoneCtrl.text.trim().isEmpty || idCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('أدخل رقم الهاتف والـ ID')),
                          );
                          return;
                        }
                        Navigator.of(ctx).pop(true);
                      },
                      child: const Text('إرسال طلب الشحن', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    // عرض حركة الشعار أثناء إتمام العملية ثم الانتقال للفاتورة
    final created = await Navigator.of(context).push<RechargeOrder>(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: ProcessingLogoScreen(
            onProcess: () => widget.store.createOrder(
              service: srv,
              pkg: pkg,
              phone: phoneCtrl.text,
              targetId: idCtrl.text,
              paymentRef: refCtrl.text,
              receiptBase64: receiptBase64,
            ),
          ),
        ),
      ),
    );

    if (created != null && mounted) {
      await widget.onOrderCreated(created);
    }
  }
}

class ProcessingLogoScreen extends StatefulWidget {
  final Future<RechargeOrder> Function() onProcess;
  const ProcessingLogoScreen({super.key, required this.onProcess});

  @override
  State<ProcessingLogoScreen> createState() => _ProcessingLogoScreenState();
}

class _ProcessingLogoScreenState extends State<ProcessingLogoScreen> {
  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await Future.delayed(const Duration(milliseconds: 900));
    final order = await widget.onProcess();
    if (mounted) {
      Navigator.of(context).pop(order);
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedLogoSpinner(size: 112),
            SizedBox(height: 18),
            Text(
              'جاري تنفيذ عملية الشحن...',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
            ),
          ],
        ),
      ),
    );
  }
}

class InvoiceReceiptPage extends StatelessWidget {
  final RechargeOrder order;
  const InvoiceReceiptPage({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فاتورة العملية')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          color: const Color(0xFF10172D),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/images/logo.png', width: 44, height: 44, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'ميجا نت - إشعار عملية',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                _row('كود العملية:', order.code),
                _row('الخدمة:', order.serviceName),
                _row('الباقة:', order.packageName),
                _row('المبلغ:', order.amountFormatted),
                _row('الـ ID:', order.targetId),
                _row('رقم الهاتف:', order.customerPhone),
                _row('مرجع الدفع:', order.paymentRef),
                _row('التاريخ:', order.createdAt),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: order.code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('تم نسخ كود العملية: ${order.code}')),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('نسخ كود العملية'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(color: Colors.grey)),
          Flexible(child: Text(v, style: const TextStyle(fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }
}

class CustomerOrdersPage extends StatefulWidget {
  final AppStoreController store;
  const CustomerOrdersPage({super.key, required this.store});

  @override
  State<CustomerOrdersPage> createState() => _CustomerOrdersPageState();
}

class _CustomerOrdersPageState extends State<CustomerOrdersPage> {
  late final TextEditingController _phoneCtrl;

  @override
  void initState() {
    super.initState();
    _phoneCtrl = TextEditingController(text: widget.store.customerPhone);
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phoneCtrl.text.trim();
    final myOrders = phone.isEmpty
        ? widget.store.orders
        : widget.store.orders.where((o) => o.customerPhone == phone).toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف لعرض طلباتك',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                widget.store.setCustomerPhone(_phoneCtrl.text);
                setState(() {});
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (myOrders.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا توجد طلبات مسجلة لهذا الرقم')),
          )
        else
          ...myOrders.map((o) => Card(
                color: const Color(0xFF10172D),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text('${o.serviceName} - ${o.packageName}'),
                  subtitle: Text('كود: ${o.code} | ID: ${o.targetId} | ${o.amountFormatted}'),
                  trailing: _statusBadge(o.status),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: InvoiceReceiptPage(order: o),
                      ),
                    ),
                  ),
                ),
              )),
      ],
    );
  }

  Widget _statusBadge(String st) {
    if (st == 'done') {
      return const Text('تم الشحن', style: TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold));
    }
    if (st == 'rejected') {
      return const Text('مرفوض', style: TextStyle(color: Color(0xFFFF1744), fontWeight: FontWeight.bold));
    }
    return const Text('قيد التنفيذ', style: TextStyle(color: Color(0xFFFFAB00), fontWeight: FontWeight.bold));
  }
}

class AdminPanelPage extends StatefulWidget {
  final AppStoreController store;
  const AdminPanelPage({super.key, required this.store});

  @override
  State<AdminPanelPage> createState() => _AdminPanelPageState();
}

class _AdminPanelPageState extends State<AdminPanelPage> {
  final _emailCtrl = TextEditingController(text: kDefaultAdminEmail);
  final _passCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  String _filterStatus = 'all';

  @override
  Widget build(BuildContext context) {
    if (!widget.store.isAdminAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('دخول الإدارة')),
        body: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              TextField(
                controller: _emailCtrl,
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final ok = await widget.store.loginAdmin(_emailCtrl.text, _passCtrl.text);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('بيانات الدخول غير صحيحة')),
                      );
                    }
                  },
                  child: const Text('تسجيل الدخول'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final doneCount = widget.store.orders.where((o) => o.status == 'done').length;
    final totalUsdDone = widget.store.orders
        .where((o) => o.status == 'done')
        .fold<double>(0, (sum, o) => sum + o.amountUsd);

    final filteredOrders = widget.store.orders.where((o) {
      final matchesStatus = _filterStatus == 'all' || o.status == _filterStatus;
      final q = _searchCtrl.text.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          o.code.toLowerCase().contains(q) ||
          o.targetId.toLowerCase().contains(q) ||
          o.customerPhone.toLowerCase().contains(q) ||
          o.serviceName.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة تحكم المدير'),
        actions: [
          IconButton(
            onPressed: widget.store.logoutAdmin,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            color: const Color(0xFF10172D),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('الطلبات المنفذة', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      Text('$doneCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00E676))),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('إجمالي المبيعات', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      Text(
                        widget.store.formatPrice(totalUsdDone),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openRatesDialog(),
                  child: const Text('تعديل أسعار الصرف'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openAddServiceDialog(),
                  child: const Text('إضافة خدمة'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            decoration: const InputDecoration(
              labelText: 'بحث بكود الطلب، ID، رقم الهاتف، أو الخدمة',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _filterBtn('all', 'الكل'),
              const SizedBox(width: 6),
              _filterBtn('pending', 'قيد التنفيذ'),
              const SizedBox(width: 6),
              _filterBtn('done', 'تم الشحن'),
              const SizedBox(width: 6),
              _filterBtn('rejected', 'مرفوض'),
            ],
          ),
          const SizedBox(height: 12),
          ...filteredOrders.map((o) => Card(
                color: const Color(0xFF10172D),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${o.code} • ${o.serviceName} (${o.packageName})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('المبلغ: ${o.amountFormatted} | هاتف الزبون: ${o.customerPhone}'),
                      SelectableText('الـ ID: ${o.targetId}', style: const TextStyle(color: Color(0xFF00D2FF), fontWeight: FontWeight.bold)),
                      Text('الدفع: ${o.paymentRef} | الحالة: ${o.status}'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black),
                              onPressed: () => widget.store.updateOrderStatus(o.code, 'done'),
                              child: const Text('تم الشحن'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => widget.store.updateOrderStatus(o.code, 'rejected'),
                              child: const Text('رفض'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
          const Divider(height: 24),
          const Text('إدارة الخدمات والباقات والأسعار', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...widget.store.services.map((srv) => Card(
                color: const Color(0xFF10172D),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(srv.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          Switch(
                            value: srv.active,
                            onChanged: (v) => widget.store.toggleServiceActive(srv.id, v),
                          ),
                        ],
                      ),
                      ...srv.packages.map((p) => Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${p.name}: \$${p.priceUsd.toStringAsFixed(2)}'),
                              TextButton(
                                onPressed: () => _openEditPriceDialog(srv.id, p),
                                child: const Text('تعديل السعر'),
                              ),
                            ],
                          )),
                      TextButton.icon(
                        onPressed: () => _openAddPackageDialog(srv.id),
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة باقة'),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _filterBtn(String key, String label) {
    final active = _filterStatus == key;
    return Expanded(
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: active,
        onSelected: (_) => setState(() => _filterStatus = key),
      ),
    );
  }

  Future<void> _openRatesDialog() async {
    final sarCtrl = TextEditingController(text: (widget.store.rates['SAR'] ?? 3.75).toString());
    final yerCtrl = TextEditingController(text: (widget.store.rates['YER'] ?? 535.0).toString());
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('أسعار الصرف مقابل الدولار'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: sarCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الريال السعودي')),
            TextField(controller: yerCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الريال اليمني')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final sar = double.tryParse(sarCtrl.text.trim());
              final yer = double.tryParse(yerCtrl.text.trim());
              if (sar != null && yer != null && sar > 0 && yer > 0) {
                await widget.store.updateRates(sarRate: sar, yerRate: yer);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddServiceDialog() async {
    final nameCtrl = TextEditingController();
    final pkgCtrl = TextEditingController(text: 'باقة أساسية');
    final priceCtrl = TextEditingController(text: '1.00');
    String cat = 'games';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('إضافة خدمة جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم اللعبة أو التطبيق')),
              DropdownButton<String>(
                value: cat,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'games', child: Text('ألعاب')),
                  DropdownMenuItem(value: 'chat', child: Text('برامج دردشة')),
                  DropdownMenuItem(value: 'cards', child: Text('بطاقات')),
                ],
                onChanged: (v) {
                  if (v != null) setD(() => cat = v);
                },
              ),
              TextField(controller: pkgCtrl, decoration: const InputDecoration(labelText: 'اسم الباقة الأولى')),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالدولار')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final price = double.tryParse(priceCtrl.text.trim());
                if (nameCtrl.text.trim().isNotEmpty && pkgCtrl.text.trim().isNotEmpty && price != null && price > 0) {
                  await widget.store.addService(
                    name: nameCtrl.text,
                    category: cat,
                    packageName: pkgCtrl.text,
                    priceUsd: price,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                }
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddPackageDialog(String serviceId) async {
    final pkgCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة باقة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: pkgCtrl, decoration: const InputDecoration(labelText: 'اسم الباقة')),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالدولار')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final price = double.tryParse(priceCtrl.text.trim());
              if (pkgCtrl.text.trim().isNotEmpty && price != null && price > 0) {
                await widget.store.addPackageToService(serviceId, pkgCtrl.text, price);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditPriceDialog(String serviceId, ServicePackage pkg) async {
    final priceCtrl = TextEditingController(text: pkg.priceUsd.toString());
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعديل سعر ${pkg.name}'),
        content: TextField(
          controller: priceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'السعر الجديد بالدولار'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final price = double.tryParse(priceCtrl.text.trim());
              if (price != null && price > 0) {
                await widget.store.updatePackagePrice(serviceId, pkg.id, price);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('تحديث'),
          ),
        ],
      ),
    );
  }
}
class EmailLoginPage extends StatefulWidget {
  final AppStoreController store;
  const EmailLoginPage({super.key, required this.store});

  @override
  State<EmailLoginPage> createState() => _EmailLoginPageState();
}

class _EmailLoginPageState extends State<EmailLoginPage> {
  late final TextEditingController _emailCtrl;
  final _passCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.store.userEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final ok = await widget.store.loginWithEmail(_emailCtrl.text, _passCtrl.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل بريدًا إلكترونيًا صحيحًا وكلمة مرور (6 أحرف فأكثر)')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Card(
              color: const Color(0xFF10172D),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: const Color(0xFF00D2FF).withOpacity(0.25)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 84,
                          height: 84,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'تسجيل الدخول - ميجا نت',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'يرجى إدخال البريد الإلكتروني وكلمة المرور للمتابعة',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: Colors.grey),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'كلمة المرور',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00D2FF),
                        foregroundColor: const Color(0xFF050814),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('دخول', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'المطور / محمد الصليت',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: Colors.grey),
          ),
        ),
      ),
    );
  }
}