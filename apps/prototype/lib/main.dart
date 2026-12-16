import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'customer/customer_app.dart';
import 'customer/tracking.dart';
import 'rider/rider_app.dart';
import 'web/admin.dart';
import 'web/merchant.dart';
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
  Proto? open;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Byahe365 prototype',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: open == null ? Launcher(onOpen: (p) => setState(() => open = p)) : _Stage(proto: open!, onBack: () => setState(() => open = null)),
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
        'Order food, see the road route and fee, track the rider on the hex map, inbox, KYC, delete account.',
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
        'Live hex map, late-order alert, KYC, applications, riders and assign, permissions.',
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
                  'Clickable screens with sample data. No backend yet. Cash only, no tickets this sprint.',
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
                  'Try this: Customer → Food → Kusina ni Aling Nena → add Tapsilog → Checkout → Place order → watch tracking. '
                  'Then Partner → Log in → Go online → Grab → pick a route → Confirm → Picked up → Simulate a wrong turn.',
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
      navigatorKey: proto == Proto.customer ? customerNavKey : null,
      home: switch (proto) {
        Proto.customer => const CustomerApp(),
        Proto.rider => const RiderApp(),
        Proto.merchant => MerchantPortal(onLogout: onBack),
        Proto.admin => AdminPortal(onLogout: onBack),
      },
    );
    final size = MediaQuery.of(context).size;
    final frame = mobile && size.width > 600 && size.height > 700;
    return Scaffold(
      backgroundColor: frame ? const Color(0xFFE9EFED) : Colors.white,
      body: Stack(
        children: [
          if (frame)
            Center(
              child: Container(
                width: 400,
                height: (size.height - 40).clamp(600, 860),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BColors.ink,
                  borderRadius: BorderRadius.circular(48),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 30, offset: Offset(0, 12))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(38),
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(size: const Size(380, 840), padding: const EdgeInsets.only(top: 24)),
                    child: app,
                  ),
                ),
              ),
            )
          else
            Positioned.fill(child: app),
          Positioned(
            left: frame ? 20 : 0,
            right: frame ? null : 0,
            top: frame ? 20 : 0,
            child: SafeArea(
              child: Align(
                alignment: frame ? Alignment.topLeft : Alignment.topCenter,
                child: Material(
                  color: BColors.ink.withValues(alpha: 0.75),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
                  child: InkWell(
                    onTap: onBack,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.apps, color: Colors.white, size: 14),
                          SizedBox(width: 4),
                          Text(
                            'All prototypes',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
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
