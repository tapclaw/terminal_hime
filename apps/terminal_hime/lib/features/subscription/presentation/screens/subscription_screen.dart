import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../providers/subscription_provider.dart';

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  Offerings? _offerings;
  bool _loadingOfferings = true;

  @override
  void initState() {
    super.initState();
    _loadOfferings();
  }

  Future<void> _loadOfferings() async {
    try {
      final offerings = await Purchases.getOfferings();
      setState(() {
        _offerings = offerings;
        _loadingOfferings = false;
      });
    } catch (e) {
      setState(() => _loadingOfferings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subState = ref.watch(subscriptionNotifierProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      body: _loadingOfferings || subState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _FeatureItem(
                  icon: Icons.link_off,
                  text: 'Unlimited connections',
                ),
                _FeatureItem(
                  icon: Icons.mic,
                  text: 'Voice input (Whisper & System)',
                ),
                _FeatureItem(
                  icon: Icons.notifications_active,
                  text: 'Claude Code notifications',
                ),
                _FeatureItem(icon: Icons.wifi_tethering, text: 'Mosh protocol'),
                _FeatureItem(icon: Icons.terminal, text: 'Tmux integration'),
                const SizedBox(height: 24),

                if (subState.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      subState.errorMessage!,
                      style: TextStyle(color: cs.error),
                    ),
                  ),

                if (_offerings?.current != null)
                  for (final package in _offerings!.current!.availablePackages)
                    _PackageCard(
                      package: package,
                      onTap: () => ref
                          .read(subscriptionNotifierProvider.notifier)
                          .purchase(package),
                    ),

                const SizedBox(height: 16),

                TextButton(
                  onPressed: () =>
                      ref.read(subscriptionNotifierProvider.notifier).restore(),
                  child: const Text('Restore Purchases'),
                ),

                const SizedBox(height: 8),
                const Text(
                  'Payment will be charged to your Apple ID / Google Play account. '
                  'Subscription automatically renews unless cancelled at least 24 hours before the end of the current period.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          const SizedBox(width: 12),
          Text(text, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.onTap});
  final Package package;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = package.storeProduct;
    final hasIntroOffer = product.introductoryPrice != null;
    final buttonLabel = hasIntroOffer
        ? 'Start Free Trial'
        : product.priceString;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        title: Text(product.title),
        subtitle: Text(
          hasIntroOffer
              ? '${product.priceString} after 7-day free trial'
              : product.description,
        ),
        trailing: FilledButton(onPressed: onTap, child: Text(buttonLabel)),
      ),
    );
  }
}
