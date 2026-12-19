part of 'merchant.dart';

/// Store categories: pick 1 to 3 from the list the admin keeps.
class StoreCategoriesBox extends StatelessWidget {
  const StoreCategoriesBox({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: storeCategories,
    builder: (context, _) {
      final list = storeCategories.of(_rest.kind);
      return Box(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Categories', style: ts(15, w: w8))),
                Text('${_rest.categories.length}/${StoreCategories.maxPerStore}', style: ts(12, w: w8, color: BColors.s500)),
              ],
            ),
            const SizedBox(height: 2),
            Text('Customers filter stores by these. Pick up to ${StoreCategories.maxPerStore}. The list is managed by Byahe365.', style: ts(12, color: BColors.s500)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in list)
                  FilterChip(
                    label: Text(c, style: ts(13, w: w7, color: _rest.categories.contains(c) ? Colors.white : BColors.s700)),
                    selected: _rest.categories.contains(c),
                    showCheckmark: true,
                    checkmarkColor: Colors.white,
                    selectedColor: BColors.green,
                    backgroundColor: Colors.white,
                    side: BorderSide(color: _rest.categories.contains(c) ? BColors.green : BColors.s200),
                    onSelected: (_) {
                      final err = storeCategories.toggle(_rest, c);
                      if (err != null) snack(context, err);
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// Large cash orders need a deposit to the store's official payment account.
class LargeOrderBox extends StatefulWidget {
  const LargeOrderBox({super.key});
  @override
  State<LargeOrderBox> createState() => _LargeOrderBoxState();
}

class _LargeOrderBoxState extends State<LargeOrderBox> {
  final s = settingsOf(_rest);
  late final _amount = TextEditingController(text: s.largeOrderAmount.toStringAsFixed(0));
  late final _value = TextEditingController(text: s.depositValue.toStringAsFixed(0));
  late final _name = TextEditingController(text: s.accountName);

  @override
  void dispose() {
    _amount.dispose();
    _value.dispose();
    _name.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) {
    setState(f);
    s.changed();
  }

  Widget _num(String label, TextEditingController c, String prefix, ValueChanged<double> on) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(12, w: w7, color: BColors.s700)),
      const SizedBox(height: 6),
      TextField(
        controller: c,
        keyboardType: TextInputType.number,
        style: ts(14, w: w7),
        onChanged: (v) => _set(() => on(double.tryParse(v) ?? 0)),
        decoration: InputDecoration(
          prefixText: prefix,
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: BColors.s200, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: BColors.green, width: 1.5)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final example = (s.largeOrderAmount <= 0 ? 2000 : s.largeOrderAmount).toDouble();
    final dep = s.depositFor(example);
    return Box(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Large order deposit', style: ts(15, w: w8))),
              Toggle(s.largeOrderOn, (v) => _set(() => s.largeOrderOn = v)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Cash orders at or above this amount (items total) need a deposit first. The deposit is taken off the cash paid at delivery.',
            style: ts(12, color: BColors.s500, h: 1.4),
          ),
          if (s.largeOrderOn) ...[
            const SizedBox(height: 14),
            _num('Large order from', _amount, '₱ ', (v) => s.largeOrderAmount = v),
            const SizedBox(height: 14),
            Text('Deposit', style: ts(12, w: w7, color: BColors.s700)),
            const SizedBox(height: 6),
            SegmentedButton<DepositType>(
              segments: const [
                ButtonSegment(value: DepositType.percent, label: Text('Percent %')),
                ButtonSegment(value: DepositType.fixed, label: Text('Fixed ₱')),
              ],
              selected: {s.depositType},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _set(() => s.depositType = v.first),
            ),
            const SizedBox(height: 10),
            _num(s.depositType == DepositType.percent ? 'Deposit percentage' : 'Deposit amount', _value, s.depositType == DepositType.percent ? '% ' : '₱ ', (v) {
              s.depositValue = s.depositType == DepositType.percent ? v.clamp(0, 100).toDouble() : v;
            }),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Example: a ${peso(example)} order → deposit ${peso(dep)} now, ${peso(example - dep)} cash at delivery (plus the delivery fee).',
                style: ts(12, w: w6, color: BColors.greenDark, h: 1.4),
              ),
            ),
            const SizedBox(height: 18),
            const Divider(height: 1, color: BColors.s100),
            const SizedBox(height: 16),
            Text('Official payment deposit account', style: ts(14, w: w8)),
            const SizedBox(height: 2),
            Text('Customers pay the deposit here. The QR shows in the order chat.', style: ts(12, color: BColors.s500)),
            const SizedBox(height: 12),
            DropdownButtonFormField<PayChannel>(
              initialValue: s.channel,
              decoration: InputDecoration(
                labelText: 'Account type',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: [for (final c in PayChannel.values) DropdownMenuItem(value: c, child: Text(c.label, style: ts(14)))],
              onChanged: (v) => _set(() => s.channel = v ?? s.channel),
            ),
            const SizedBox(height: 12),
            Text('Account name', style: ts(12, w: w7, color: BColors.s700)),
            const SizedBox(height: 6),
            TextField(
              controller: _name,
              style: ts(14),
              onChanged: (v) => _set(() => s.accountName = v),
              decoration: InputDecoration(
                hintText: 'As shown in the payment app',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: BColors.s200, width: 1.5)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: BColors.green, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                s.qrUploaded
                    ? DepositQr(_rest, size: 110)
                    : Container(
                        width: 110,
                        height: 110,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: BColors.s50, borderRadius: BorderRadius.circular(10), border: Border.all(color: BColors.s300)),
                        child: fa(FA.qrcode, size: 30, color: BColors.s300),
                      ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.qrUploaded ? 'QR uploaded' : 'No QR yet', style: ts(13, w: w8, color: s.qrUploaded ? const Color(0xFF16A34A) : BColors.orangeText)),
                      const SizedBox(height: 4),
                      Text(
                        s.qrUploaded ? 'Shown to customers with the account name.' : 'Upload the QR from your ${s.channel.label} app. Deposits are off until you do.',
                        style: ts(12, color: BColors.s500, h: 1.4),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          _set(() => s.qrUploaded = true);
                          snack(context, 'QR uploaded (sample image in the prototype).');
                        },
                        icon: fa(FA.upload, size: 12, color: BColors.green),
                        label: Text(s.qrUploaded ? 'Replace QR' : 'Upload QR', style: ts(13, w: w8, color: BColors.green)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!s.active) ...[
              const SizedBox(height: 10),
              Text('Deposits are not asked until the QR is uploaded.', style: ts(12, w: w7, color: BColors.orangeText)),
            ],
          ],
        ],
      ),
    );
  }
}
