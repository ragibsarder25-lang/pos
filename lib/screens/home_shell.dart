import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/pharmacy_provider.dart';
import 'accounts_screen.dart';
import 'inventory_screen.dart';
import 'owner_dashboard_screen.dart';
import 'pos_screen.dart';
import 'reports_employees_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PharmacyProvider>();

    if (provider.isLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Loading Offline Pharmacy Database...'),
            ],
          ),
        ),
      );
    }

    final pages = [
      OwnerDashboardScreen(
        onOpenPos: () => setState(() => _tabIndex = 1),
        onOpenInventory: () => setState(() => _tabIndex = 2),
      ),
      const PosScreen(),
      const InventoryScreen(),
      const AccountsScreen(),
      const ReportsEmployeesScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('PharmaCare BD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            Text(
              provider.activeBranch.name,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          // Branch switcher dropdown
          PopupMenuButton<String>(
            icon: const Icon(Icons.storefront),
            tooltip: 'Switch Branch',
            onSelected: provider.switchBranch,
            itemBuilder: (_) => provider.branches
                .map(
                  (b) => PopupMenuItem<String>(
                    value: b.id,
                    child: Row(
                      children: [
                        Icon(
                          b.id == provider.activeBranchId ? Icons.check_circle : Icons.circle_outlined,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(b.name)),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          // Sync indicator button
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                onPressed: provider.isSyncing
                    ? null
                    : () async {
                        final res = await provider.runSync();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                        }
                      },
                icon: Icon(provider.isOnline ? Icons.cloud_done : Icons.cloud_off),
                tooltip: provider.isOnline ? 'Online - Tap to Sync' : 'Offline Mode',
              ),
              if (provider.pendingSyncCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.amber, shape: BoxShape.circle),
                    child: Text(
                      '${provider.pendingSyncCount}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Owner'),
          NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: 'POS'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Khata'),
          NavigationDestination(icon: Icon(Icons.analytics_outlined), selectedIcon: Icon(Icons.analytics), label: 'Reports'),
        ],
      ),
    );
  }
}
