import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/btn_text.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Services.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Profiel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(user?.displayName ?? '—'),
            subtitle: Text(user?.email ?? ''),
          ),
          if (user != null)
            StreamBuilder<Wallet>(
              stream: Services.wallet.watch(user.uid),
              builder: (_, s) => ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: const Text('Saldo'),
                subtitle: Text('${s.data?.parts.length ?? 0} onderdelen en ${s.data?.colors.length ?? 0} kleuren gekocht'),
                trailing: Text(s.hasData ? formatPrice(s.data!.credits.toDouble()) : '…',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
          if (user != null)
            StreamBuilder<List<Configuration>>(
              stream: Services.configurations.mine(user.uid),
              builder: (_, s) => ListTile(
                leading: const Icon(Icons.garage_outlined),
                title: const Text('Builds in je garage'),
                trailing: Text('${s.data?.length ?? '…'}'),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Instellingen'),
            subtitle: const Text('Besturing en beeldkwaliteit in de race'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings'),
          ),
          ListTile(
            leading: const Icon(Icons.developer_mode),
            title: const Text('Unity-modus'),
            subtitle: Text(kMockUnity ? 'Mock (zonder Unity-export)' : 'Echte Unity'),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              await Services.auth.signOut();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout),
            label: const BtnText('Uitloggen'),
          ),
        ],
      ),
    );
  }
}
