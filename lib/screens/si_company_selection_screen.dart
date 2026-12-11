import 'package:flutter/material.dart';

import '../models/si_provisioning_models.dart';
import '../services/provisioning_repository.dart';
import '../services/ulink_login_preferences.dart';
import 'si_company_dashboard_screen.dart';
import 'ulink_device_picker_screen.dart';

class SiCompanySelectionScreen extends StatefulWidget {
  const SiCompanySelectionScreen({
    super.key,
    required this.siUid,
    this.repository,
    this.loginPreferences,
  });

  final String siUid;
  final ProvisioningRepository? repository;
  final UlinkLoginPreferences? loginPreferences;

  @override
  State<SiCompanySelectionScreen> createState() =>
      _SiCompanySelectionScreenState();
}

class _SiCompanySelectionScreenState extends State<SiCompanySelectionScreen> {
  late final ProvisioningRepository _repository =
      widget.repository ?? FirestoreProvisioningRepository();
  late Future<List<ProvisioningCompany>> _companies = _load();

  Future<List<ProvisioningCompany>> _load() async {
    final companies = List<ProvisioningCompany>.of(
      await _repository.companiesForSi(widget.siUid),
    );
    companies.sort((left, right) {
      final alphabetical = left.name.toLowerCase().compareTo(
        right.name.toLowerCase(),
      );
      return alphabetical != 0 ? alphabetical : left.name.compareTo(right.name);
    });
    return companies;
  }

  void _reloadCompanies() {
    setState(() {
      _companies = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Select Company'),
      flexibleSpace: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFFFF6FA6).withValues(alpha: .34),
                const Color(0xFF8C5CE8).withValues(alpha: .22),
                Colors.transparent,
              ],
              stops: const [0, .64, 1],
            ),
          ),
        ),
      ),
      actions: [
        UlinkLogoutButton(loginPreferences: widget.loginPreferences),
      ],
    ),
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: _CompanySelectionHero(siUid: widget.siUid),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF6FA6), Color(0xFF8955D9)],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.bluetooth_connected_outlined),
                label: const Text('Connect to U-Link Settings'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UlinkDevicePickerScreen(
                      loginPreferences: widget.loginPreferences,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ProvisioningCompany>>(
              future: _companies,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: _CompanySelectionStaticSurface(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _LoadError(
                    message: snapshot.error is ProvisioningException
                        ? snapshot.error.toString()
                        : 'Could not load your assigned companies.',
                    onRetry: _reloadCompanies,
                  );
                }
                final companies = snapshot.data ?? const <ProvisioningCompany>[];
                if (companies.isEmpty) {
                  return _EmptyCompanies(onRefresh: _reloadCompanies);
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: companies.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final company = companies[index];
                    return _CompanySelectionRow(
                      company: company,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SiCompanyDashboardScreen(
                            siUid: widget.siUid,
                            company: company,
                            repository: _repository,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _CompanySelectionStaticSurface extends StatelessWidget {
  const _CompanySelectionStaticSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: child,
  );
}

class _CompanySelectionHero extends StatelessWidget {
  const _CompanySelectionHero({required this.siUid});

  final String siUid;

  @override
  Widget build(BuildContext context) => _CompanySelectionStaticSurface(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF7AA8), Color(0xFF8857DB)],
              ),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(Icons.business_outlined, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company selection',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  'Assigned companies',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  siUid,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    letterSpacing: .6,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_outlined),
        ],
      ),
    ),
  );
}

class _CompanySelectionRow extends StatelessWidget {
  const _CompanySelectionRow({required this.company, required this.onTap});

  final ProvisioningCompany company;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        decoration: BoxDecoration(
          color: Theme.of(
            context,
          ).colorScheme.surfaceContainerHigh.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: .3),
              ),
            ),
            child: Icon(
              Icons.business_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          title: Text(company.name),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CompanySelectionStatusChip(
                  label: 'Assigned to this System Integrator',
                  icon: Icons.verified_outlined,
                ),
                const SizedBox(height: 7),
                Text(
                  'Company ID: ${company.id}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
    ),
  );
}

class _CompanySelectionStatusChip extends StatelessWidget {
  const _CompanySelectionStatusChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _EmptyCompanies extends StatelessWidget {
  const _EmptyCompanies({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Center(
    child: _CompanySelectionStaticSurface(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.business_center_outlined, size: 36),
            const SizedBox(height: 12),
            const Text(
              'No companies are assigned to this System Integrator.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_outlined),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: _CompanySelectionStaticSurface(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 36,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_outlined),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    ),
  );
}
