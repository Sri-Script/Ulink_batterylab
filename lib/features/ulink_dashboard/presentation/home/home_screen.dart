import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../models/ulink_api_models.dart';
import '../widgets/dashboard_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.companies,
    required this.stock,
    required this.assignedCount,
    required this.onOpenSettings,
    required this.onOpenCompany,
    required this.onRefresh,
  });

  final List<ApiCompany> companies;
  final List<ApiUlink> stock;
  final int assignedCount;
  final VoidCallback onOpenSettings;
  final ValueChanged<ApiCompany> onOpenCompany;
  final Future<void> Function() onRefresh;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  bool _showAllStock = false;

  @override
  Widget build(BuildContext context) {
    final companies = widget.companies
        .where(
          (company) =>
              company.cName.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    final stock = _showAllStock ? widget.stock : widget.stock.take(3).toList();
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        key: const PageStorageKey('ulink-home-scroll'),
        padding: const EdgeInsets.fromLTRB(
          AppTokens.s16,
          AppTokens.s16,
          AppTokens.s16,
          AppTokens.s24,
        ),
        children: [
          Semantics(
            label: 'Connect to Ulink Settings',
            button: true,
            child: AppCard(
              accent: true,
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Material(
                color: Theme.of(
                  context,
                ).colorScheme.surface.withValues(alpha: 0),
                child: InkWell(
                  onTap: widget.onOpenSettings,
                  borderRadius: BorderRadius.circular(AppTokens.r20),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF7BAA), Color(0xFF8955D9)],
                          ),
                          borderRadius: BorderRadius.circular(AppTokens.r16),
                        ),
                        child: const Icon(
                          Icons.bluetooth_searching_outlined,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Connect to Ulink Settings',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppTokens.s4),
                            Text(
                              'Find a Ulink and manage its settings.',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).extension<UlinkThemeTokens>()!.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppTokens.s8),
                      const Flexible(
                        child: StatusChip(
                          label: 'Disconnected',
                          icon: Icons.bluetooth_disabled_outlined,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s24),
          const SectionHeader(
            title: 'Overview',
            subtitle: 'Provisioning inventory at a glance',
          ),
          const SizedBox(height: AppTokens.s12),
          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'Companies',
                  value: '${widget.companies.length}',
                  icon: Icons.apartment_outlined,
                ),
              ),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: StatCard(
                  label: 'In Stock',
                  value: '${widget.stock.length}',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: StatCard(
                  label: 'Assigned Ulinks',
                  value: '${widget.assignedCount}',
                  icon: Icons.hub_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s24),
          const SectionHeader(
            title: 'Companies',
            subtitle: 'Open a Company to view its Ulinks and devices',
          ),
          if (widget.companies.length > 5) ...[
            const SizedBox(height: AppTokens.s12),
            TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search companies',
                filled: true,
                fillColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHigh.withValues(alpha: .9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.r16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.s8),
          if (companies.isEmpty)
            const AppCard(
              child: EmptyState(
                icon: Icons.apartment_outlined,
                message: 'No companies are assigned to this System Integrator.',
              ),
            ),
          ...companies.map(
            (company) => Padding(
              padding: const EdgeInsets.only(top: AppTokens.s8),
              child: AppCard(
                solid: true,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s16,
                    vertical: AppTokens.s4,
                  ),
                  title: Text(company.cName),
                  subtitle: Text(
                    company.uCount == null
                        ? 'Ulink count unavailable'
                        : '${company.uCount} Ulinks',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip(
                        label: company.cia == null
                            ? 'Status unknown'
                            : company.cia!
                            ? 'Active'
                            : 'Inactive',
                        icon: company.cia == true
                            ? Icons.check_circle_outline
                            : Icons.pause_circle_outline,
                        color: company.cia == true
                            ? Theme.of(
                                context,
                              ).extension<UlinkThemeTokens>()!.success
                            : Theme.of(
                                context,
                              ).extension<UlinkThemeTokens>()!.warning,
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => widget.onOpenCompany(company),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s24),
          SectionHeader(
            title: 'Ulinks In Stock',
            subtitle: '${widget.stock.length} eligible records',
            trailing: widget.stock.length > 3
                ? TextButton(
                    onPressed: () =>
                        setState(() => _showAllStock = !_showAllStock),
                    child: Text(_showAllStock ? 'Show less' : 'View all'),
                  )
                : null,
          ),
          const SizedBox(height: AppTokens.s8),
          if (stock.isEmpty)
            const AppCard(
              child: EmptyState(
                icon: Icons.inventory_2_outlined,
                message: 'No eligible Ulinks are in stock.',
              ),
            ),
          ...stock.map(
            (ulink) => Padding(
              padding: const EdgeInsets.only(top: AppTokens.s8),
              child: AppCard(
                solid: true,
                child: ListTile(
                  leading: Icon(
                    Icons.memory_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(ulink.uCode),
                  trailing: StatusChip(
                    label: 'Not flashed',
                    icon: Icons.pending_outlined,
                    color: Theme.of(
                      context,
                    ).extension<UlinkThemeTokens>()!.warning,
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
