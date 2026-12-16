import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';

String kycStatus = 'approved';

class ProfileTab extends StatefulWidget {
  final VoidCallback onLogout;
  final bool rider;
  const ProfileTab({super.key, required this.onLogout, this.rider = false});
  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 32,
                backgroundColor: BColors.mint,
                child: Icon(Icons.person, size: 34, color: BColors.green),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.rider ? 'Ramon Castillo' : 'Juan Dela Cruz', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(widget.rider ? 'BYAHE-R4512 · Delivery rider' : 'BYAHE-C1029 · Customer', style: const TextStyle(color: BColors.muted, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: Icon(kycStatus == 'approved' ? Icons.verified_user : Icons.hourglass_top, color: kycStatus == 'approved' ? BColors.ok : BColors.orange),
              title: const Text('ID verification (KYC)', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                kycStatus == 'approved'
                    ? 'Approved'
                    : kycStatus == 'pending'
                    ? 'Waiting for review'
                    : 'Not started',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen()));
                setState(() {});
              },
            ),
          ),
          const SizedBox(height: 10),
          if (widget.rider)
            const Card(
              child: ListTile(
                leading: Icon(Icons.two_wheeler, color: BColors.green),
                title: Text('Vehicle', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Motorcycle · MC 4512 · Calapan'),
              ),
            )
          else
            Card(
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined, color: BColors.green),
                title: const Text('Saved addresses', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${addresses.length} saved'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressesScreen())),
              ),
            ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: true,
                  onChanged: (_) {},
                  title: const Text('Push notifications'),
                  secondary: const Icon(Icons.notifications_active_outlined),
                ),
                const Divider(),
                SwitchListTile(
                  value: true,
                  onChanged: (_) {},
                  title: Text(widget.rider ? 'Loud new-order sound' : 'Order sounds'),
                  secondary: const Icon(Icons.volume_up_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy policy'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => toast(context, 'Opens byahe365.com/privacy'),
                ),
                const Divider(),
                ListTile(leading: const Icon(Icons.help_outline), title: const Text('Help and support'), onTap: () => toast(context, 'Opens help')),
                const Divider(),
                ListTile(leading: const Icon(Icons.logout), title: const Text('Log out'), onTap: widget.onLogout),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: BColors.danger),
              title: const Text(
                'Delete my account',
                style: TextStyle(color: BColors.danger, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Required by Google Play and the App Store'),
              onTap: () async {
                final ok = await confirmDialog(
                  context,
                  'Delete your account?',
                  'We delete your profile, addresses and ID photos. We keep order records the law requires. This cannot be undone.',
                  ok: 'Delete',
                  danger: true,
                );
                if (ok) widget.onLogout();
              },
            ),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text('Byahe365 prototype v0.1', style: TextStyle(fontSize: 12, color: BColors.muted)),
          ),
        ],
      ),
    );
  }
}

class KycScreen extends StatefulWidget {
  const KycScreen({super.key});
  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  String idType = 'PhilSys National ID';
  final shots = <String>{};
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ID verification')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (kycStatus == 'approved')
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: const Color(0xFFDCFAE6), borderRadius: BorderRadius.circular(14)),
              child: const Row(
                children: [
                  Icon(Icons.verified, color: Color(0xFF067647)),
                  SizedBox(width: 8),
                  Text('Your ID is approved', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          const Text('Upload a valid government ID. An admin checks it within 24 hours.', style: TextStyle(color: BColors.muted)),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: idType,
            decoration: const InputDecoration(labelText: 'ID type'),
            items: ['PhilSys National ID', "Driver's License", 'UMID', 'Passport', 'Postal ID'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (v) => setState(() => idType = v!),
          ),
          const SizedBox(height: 16),
          for (final s in ['Front of ID', 'Back of ID', 'Selfie holding the ID'])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                onTap: () => setState(() => shots.add(s)),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 84,
                  decoration: BoxDecoration(
                    color: shots.contains(s) ? BColors.mint : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: shots.contains(s) ? BColors.green : BColors.line, width: 1.5),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(shots.contains(s) ? Icons.check_circle : Icons.photo_camera_outlined, color: BColors.green),
                      const SizedBox(width: 10),
                      Text(shots.contains(s) ? '$s added' : 'Take photo: $s', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: shots.length == 3
                ? () {
                    kycStatus = 'pending';
                    toast(context, 'Sent. We will notify you when it is checked.');
                    Navigator.pop(context);
                  }
                : null,
            child: const Text('Submit for review'),
          ),
        ],
      ),
    );
  }
}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final a in addresses) ...[
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SizedBox(
                    height: 120,
                    child: ByaheMap(
                      fit: [a.pin],
                      interactive: false,
                      pins: [MapPin(a.pin, Icons.location_on, BColors.green)],
                      padding: const EdgeInsets.all(140),
                    ),
                  ),
                  ListTile(
                    title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.line),
                    trailing: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddAddressScreen())),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Add address'),
          ),
        ],
      ),
    );
  }
}

class AddAddressScreen extends StatelessWidget {
  const AddAddressScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New address')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const TextField(
            decoration: InputDecoration(labelText: 'Label', hintText: 'Home, Work, Lola\'s house'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField(
            initialValue: 'Oriental Mindoro',
            decoration: const InputDecoration(labelText: 'Province (PSGC)'),
            items: const [DropdownMenuItem(value: 'Oriental Mindoro', child: Text('Oriental Mindoro'))],
            onChanged: (_) {},
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField(
            initialValue: 'Calapan City',
            decoration: const InputDecoration(labelText: 'City'),
            items: const [DropdownMenuItem(value: 'Calapan City', child: Text('Calapan City'))],
            onChanged: (_) {},
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'Barangay'),
            items: [
              'Lalud',
              'Camilmil',
              'Sto. Niño',
              'Ilaya',
              'Ibaba East',
              'Guinobatan',
              'Bayanan I',
            ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (_) {},
          ),
          const SizedBox(height: 12),
          const TextField(decoration: InputDecoration(labelText: 'Street, house no., landmark')),
          const SizedBox(height: 16),
          const Text('Move the map to place the pin on your door', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 200,
              child: Stack(
                children: [
                  ByaheMap(fit: [homeAddress.pin], padding: const EdgeInsets.all(120)),
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 30),
                      child: Icon(Icons.location_on, size: 44, color: BColors.orange),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Save address')),
        ],
      ),
    );
  }
}
