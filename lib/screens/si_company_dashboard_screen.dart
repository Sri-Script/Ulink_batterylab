import 'package:flutter/material.dart';

import '../models/si_provisioning_models.dart';
import '../services/provisioning_repository.dart';
import '../services/ulink_provisioning_protocol.dart';

class SiCompanyDashboardScreen extends StatelessWidget {
  const SiCompanyDashboardScreen({
    super.key,
    required this.siUid,
    required this.company,
    required this.repository,
  });

  final String siUid;
  final ProvisioningCompany company;
  final ProvisioningRepository repository;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(company.name),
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
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _CompanyHubHero(company: company, siUid: siUid),
          const SizedBox(height: 20),
          Text('Company Dashboard', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _CompanyHubActionCard(
            title: 'Flash new U-Link',
            detail: 'Select an available U-Code for this company.',
            status: 'Available U-Codes',
            icon: Icons.flash_on_outlined,
            colors: const [Color(0xFFFF719D), Color(0xFF9259D7)],
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AvailableUcodesScreen(
                  siUid: siUid,
                  company: company,
                  repository: repository,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _CompanyHubActionCard(
            title: 'Add device to assigned U-Link',
            detail: 'Open the company’s assigned U-Links.',
            status: 'Assigned U-Links',
            icon: Icons.add_link_outlined,
            colors: const [Color(0xFF775FE0), Color(0xFF3E80C8)],
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AssignedUlinksScreen(
                  siUid: siUid,
                  company: company,
                  repository: repository,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _CompanyHubStaticSurface(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Choose an action to work with the company’s existing U-Link assignments.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CompanyHubStaticSurface extends StatelessWidget {
  const _CompanyHubStaticSurface({required this.child});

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

class _CompanyHubHero extends StatelessWidget {
  const _CompanyHubHero({required this.company, required this.siUid});

  final ProvisioningCompany company;
  final String siUid;

  @override
  Widget build(BuildContext context) => _CompanyHubStaticSurface(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF7AA8), Color(0xFF8857DB)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.business_outlined, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company hub',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  company.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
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
          _CompanyHubStatusChip(label: 'SI access', value: siUid),
        ],
      ),
    ),
  );
}

class _CompanyHubActionCard extends StatelessWidget {
  const _CompanyHubActionCard({
    required this.title,
    required this.detail,
    required this.status,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String title;
  final String detail;
  final String status;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        height: 148,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white),
                const Spacer(),
                const Icon(Icons.arrow_forward_outlined, color: Colors.white),
              ],
            ),
            const Spacer(),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 8),
            _CompanyHubActionStatus(label: status),
          ],
        ),
      ),
    ),
  );
}

class _CompanyHubStatusChip extends StatelessWidget {
  const _CompanyHubStatusChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 88, minHeight: 32),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .35),
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontFamily: 'monospace',
          ),
        ),
      ],
    ),
  );
}

class _CompanyHubActionStatus extends StatelessWidget {
  const _CompanyHubActionStatus({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 26),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: .36)),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Colors.white,
      ),
    ),
  );
}

class AvailableUcodesScreen extends StatefulWidget {
  const AvailableUcodesScreen({
    super.key,
    required this.siUid,
    required this.company,
    required this.repository,
  });
  final String siUid;
  final ProvisioningCompany company;
  final ProvisioningRepository repository;

  @override
  State<AvailableUcodesScreen> createState() => _AvailableUcodesScreenState();
}

class _AvailableUcodesScreenState extends State<AvailableUcodesScreen> {
  late Future<List<ProvisioningUcode>> _ucodes = _load();
  Future<List<ProvisioningUcode>> _load() =>
      widget.repository.availableUcodesForSi(widget.siUid);

  Future<void> _confirm(ProvisioningUcode ucode) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      title: const Text('Confirm U-Link flash'),
      content: Text(
        'Company: ${widget.company.name}\nUCode: ${ucode.ucode}\n\n'
        '${UlinkProvisioningFirmwareSupport.ucodeWriteUnavailableMessage}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        const FilledButton(onPressed: null, child: Text('Flash U-Link')),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => _AvailableUcodesInventoryScaffold(
    future: _ucodes,
    onRetry: () => setState(() => _ucodes = _load()),
    onSelect: _confirm,
  );
}

class _AvailableUcodesInventoryScaffold extends StatelessWidget {
  const _AvailableUcodesInventoryScaffold({
    required this.future,
    required this.onRetry,
    required this.onSelect,
  });

  final Future<List<ProvisioningUcode>> future;
  final VoidCallback onRetry;
  final ValueChanged<ProvisioningUcode> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Flash new U-Link'),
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
    ),
    body: FutureBuilder<List<ProvisioningUcode>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: _AvailableUcodesStaticSurface(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: _AvailableUcodesStaticSurface(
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
                    const Text(
                      'Unable to load available U-Codes.',
                      textAlign: TextAlign.center,
                    ),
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
        final ucodes = snapshot.data ?? const <ProvisioningUcode>[];
        if (ucodes.isEmpty) {
          return const Center(
            child: _AvailableUcodesStaticSurface(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inventory_2_outlined, size: 36),
                    SizedBox(height: 12),
                    Text(
                      'No available UCodes are assigned to this SI.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: ucodes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, index) => _AvailableUcodeInventoryRow(
            ucode: ucodes[index],
            onTap: () => onSelect(ucodes[index]),
          ),
        );
      },
    ),
  );
}

class _AvailableUcodesStaticSurface extends StatelessWidget {
  const _AvailableUcodesStaticSurface({required this.child});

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

class _AvailableUcodeInventoryRow extends StatelessWidget {
  const _AvailableUcodeInventoryRow({
    required this.ucode,
    required this.onTap,
  });

  final ProvisioningUcode ucode;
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
            width: 88,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: .3),
              ),
            ),
            child: Text(
              ucode.ucode,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          title: Text(ucode.ucode),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _AvailableUcodeStatusChip(
              label: 'Available',
              icon: Icons.check_circle_outline,
            ),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF719D), Color(0xFF9259D7)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Flash', style: TextStyle(color: Colors.white)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_outlined, size: 16, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AvailableUcodeStatusChip extends StatelessWidget {
  const _AvailableUcodeStatusChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF2E9E6F);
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

class AssignedUlinksScreen extends StatefulWidget {
  const AssignedUlinksScreen({
    super.key,
    required this.siUid,
    required this.company,
    required this.repository,
  });
  final String siUid;
  final ProvisioningCompany company;
  final ProvisioningRepository repository;

  @override
  State<AssignedUlinksScreen> createState() => _AssignedUlinksScreenState();
}

class _AssignedUlinksScreenState extends State<AssignedUlinksScreen> {
  late Future<List<ProvisioningUcode>> _ucodes = _load();
  Future<List<ProvisioningUcode>> _load() =>
      widget.repository.assignedUcodesForCompany(widget.company.id);

  Future<void> _select(ProvisioningUcode ucode) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      title: const Text('Selected assigned U-Link'),
      content: Text(
        'Company: ${widget.company.name}\nUCode: ${ucode.ucode}\n\n'
        'This firmware does not provide a documented UCode advertisement '
        'format, so the app cannot safely select this U-Link for connection.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        const FilledButton(
          onPressed: null,
          child: Text('Connect selected U-Link'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => _AssignedUlinksInventoryScaffold(
    future: _ucodes,
    onRetry: () => setState(() => _ucodes = _load()),
    onSelect: _select,
  );
}

class _AssignedUlinksInventoryScaffold extends StatelessWidget {
  const _AssignedUlinksInventoryScaffold({
    required this.future,
    required this.onRetry,
    required this.onSelect,
  });

  final Future<List<ProvisioningUcode>> future;
  final VoidCallback onRetry;
  final ValueChanged<ProvisioningUcode> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Assigned U-Links'),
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
    ),
    body: FutureBuilder<List<ProvisioningUcode>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: _AssignedUlinksStaticSurface(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: _AssignedUlinksStaticSurface(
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
                    const Text(
                      'Unable to load assigned U-Links.',
                      textAlign: TextAlign.center,
                    ),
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
        final ucodes = snapshot.data ?? const <ProvisioningUcode>[];
        if (ucodes.isEmpty) {
          return const Center(
            child: _AssignedUlinksStaticSurface(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.link_off_outlined, size: 36),
                    SizedBox(height: 12),
                    Text(
                      'No flashed U-Links are assigned to this company.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: ucodes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, index) => _AssignedUlinkInventoryRow(
            ucode: ucodes[index],
            onTap: () => onSelect(ucodes[index]),
          ),
        );
      },
    ),
  );
}

class _AssignedUlinksStaticSurface extends StatelessWidget {
  const _AssignedUlinksStaticSurface({required this.child});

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

class _AssignedUlinkInventoryRow extends StatelessWidget {
  const _AssignedUlinkInventoryRow({
    required this.ucode,
    required this.onTap,
  });

  final ProvisioningUcode ucode;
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
            width: 88,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: .3),
              ),
            ),
            child: Text(
              ucode.ucode,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          title: Text(ucode.ucode),
          subtitle: const Padding(
            padding: EdgeInsets.only(top: 8),
            child: _AssignedUlinkStatusChip(),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF775FE0), Color(0xFF3E80C8)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Select', style: TextStyle(color: Colors.white)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_outlined, size: 16, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AssignedUlinkStatusChip extends StatelessWidget {
  const _AssignedUlinkStatusChip();

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF2E9E6F);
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
          Icon(Icons.link_outlined, size: 14, color: color),
          const SizedBox(width: 4),
          Text('Assigned U-Link', style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}
