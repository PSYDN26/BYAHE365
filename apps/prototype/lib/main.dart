import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'admin/admin.dart';
import 'customer/customer_app.dart';
import 'merchant/merchant.dart';
import 'rider/rider_app.dart';
import 'widgets/common.dart';

void main() => runApp(const PrototypeApp());

enum Proto { customer, rider, merchant, admin }

/// Prototype launcher. The real build has two mobile apps and one web app.
class PrototypeApp extends StatefulWidget {
  const PrototypeApp({super.key});
  @override
  State<PrototypeApp> createState() => _PrototypeAppState();
}

class _PrototypeAppState extends State<PrototypeApp> {
  // Optional deep link: ?app=customer|rider|merchant|admin
  Proto? open = Proto.values.where((p) => p.name == Uri.base.queryParameters['app']).firstOrNull;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Byahe365 prototype',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: open == null ? Launcher(onOpen: (p) => setState(() => open = p)) : _Stage(proto: open!, onBack: () => setState(() {
                merchantFramed.value = false;
                open = null;
              }),
            ),
    );
  }
}

class Launcher extends StatelessWidget {
  final void Function(Proto) onOpen;
  const Launcher({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        Proto.customer,
        'Byahe365',
        'Customer app · Android + iOS',
        'Food, Express parcels and Pasalubong. Road route and fee, hex-map tracking, inbox, KYC, delete account.',
        Icons.phone_iphone,
      ),
      (
        Proto.rider,
        'Byahe365 Partner',
        'Rider app · Android now, iOS-ready',
        'Go online, loud new-order alert, confirm the road route, hex tracking with off-route warning, cash collect.',
        Icons.two_wheeler,
      ),
      (
        Proto.merchant,
        'Merchant portal',
        'Web · partners.byahe365.com',
        'New-order alert with sound, accept / prepare / ready board, menu, restaurant, dashboard.',
        Icons.storefront,
      ),
      (
        Proto.admin,
        'Admin portal',
        'Web · partners.byahe365.com',
        'Homepage editor (photos, deals, featured food), live hex map, KYC, applications, riders, permissions.',
        Icons.admin_panel_settings,
      ),
    ];
    return Scaffold(
      backgroundColor: BColors.green,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 8),
                const Logo(size: 44, white: true),
                const SizedBox(height: 24),
                const Text(
                  'MVP prototype',
                  style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.05),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Launch scope: Food, Express (parcels) and Pasalubong only, nothing "coming soon". Sample data, no backend. Cash only.',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 28),
                LayoutBuilder(
                  builder: (c, k) {
                    final two = k.maxWidth > 700;
                    final w = two ? (k.maxWidth - 16) / 2 : k.maxWidth;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        for (final card in cards)
                          SizedBox(
                            width: w,
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(22),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(22),
                                onTap: () => onOpen(card.$1),
                                child: Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                          color: card.$1 == Proto.rider ? BColors.cream : BColors.mint,
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Icon(card.$5, color: card.$1 == Proto.rider ? BColors.orangeText : BColors.green, size: 28),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(card.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                            Text(
                                              card.$3,
                                              style: const TextStyle(color: BColors.greenLight, fontWeight: FontWeight.w700, fontSize: 13),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(card.$4, style: const TextStyle(color: BColors.muted, fontSize: 14, height: 1.4)),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.arrow_forward, color: BColors.green),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                const Text(
                  'Try this: Customer → Sign In → Food → Kusina ni Aling Nena → + Tapsilog → View Cart → Place Order → Track Order. '
                  'Express: Home → Express → add a recipient → Book. Pasalubong: Home → Pasalubong → a shop → add items. '
                  'Admin → Homepage: change photos, deals or featured food, then open the customer app to see it. '
                  'Partner → Sign In → Continue → turn Online → Accept Order → pick a route → Confirm Route → Picked Up → simulate a wrong turn.',
                  style: TextStyle(color: Colors.white, fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Map is a sample drawing, not real Calapan roads. Hex size matches H3 resolution 9.',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  final Proto proto;
  final VoidCallback onBack;
  const _Stage({required this.proto, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final mobile = proto == Proto.customer || proto == Proto.rider;
    final app = MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: switch (proto) {
        Proto.customer => customerNavKey,
        Proto.rider => riderNavKey,
        Proto.merchant => merchantNavKey,
        Proto.admin => null,
      },
      home: switch (proto) {
        Proto.customer => const CustomerApp(),
        Proto.rider => const RiderApp(),
        Proto.merchant => const MerchantModePage(),
        Proto.admin => AdminDashboard(onExit: onBack),
      },
    );
    // FOH and phone-only merchants pick a phone mode: show that in a phone frame too.
    // The tree shape stays the same when the frame turns on or off, so the app keeps its state.
    return ValueListenableBuilder<bool>(
      valueListenable: merchantFramed,
      builder: (context, framed, _) => _frameFor(context, app, mobile || (proto == Proto.merchant && framed)),
    );
  }

  Widget _frameFor(BuildContext context, Widget app, bool mobile) {
    final size = MediaQuery.of(context).size;
    final frame = mobile && size.width > 600 && size.height > 700;
    return Scaffold(
      backgroundColor: frame ? const Color(0xFFE9EFED) : Colors.white,
      body: Stack(
        children: [
          Center(
            child: Container(
              width: frame ? 400 : size.width,
              height: frame ? (size.height - 40).clamp(600, 860) : size.height,
              padding: EdgeInsets.all(frame ? 10 : 0),
              decoration: BoxDecoration(
                color: frame ? BColors.ink : Colors.white,
                borderRadius: BorderRadius.circular(frame ? 48 : 0),
                boxShadow: frame ? const [BoxShadow(color: Color(0x33000000), blurRadius: 30, offset: Offset(0, 12))] : const [],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(frame ? 38 : 0),
                child: MediaQuery(
                  data: frame
                      ? MediaQuery.of(context).copyWith(size: const Size(380, 840), padding: const EdgeInsets.only(top: 24))
                      : MediaQuery.of(context),
                  child: app,
                ),
              ),
            ),
          ),
          Positioned(
            left: frame ? 20 : 4,
            top: frame ? 20 : null,
            bottom: frame ? null : 140,
            child: Material(
              color: BColors.s900.withValues(alpha: frame ? 0.75 : 0.45),
              borderRadius: BorderRadius.circular(99),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: onBack,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: frame ? 12 : 7, vertical: frame ? 6 : 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.apps, color: Colors.white, size: 14),
                      if (frame) ...[
                        const SizedBox(width: 6),
                        const Text('All prototypes', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
