import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../models/ulink_api_models.dart';
import '../../../../services/ulink_api_repository.dart';
import '../../../../services/ulink_login_preferences.dart';
import 'attach_more_ulinks_button.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/unflash_ulink_action.dart';

/// Presentation-only Company Ulink management view. It receives all data and
/// callbacks from the dashboard controller; it never invokes API or BLE logic.
class AttachDetachScreen extends StatelessWidget {
  const AttachDetachScreen({
    super.key,
    required this.companies,
    required this.stock,
    required this.selectedCompany,
    required this.assignedUlinks,
    required this.session,
    required this.repository,
    this.loginPreferences,
    required this.onCompanySelected,
    required this.onAttachFlash,
    required this.onUnflashCompleted,
    required this.onRetryAssigned,
  });

  final List<ApiCompany> companies;
  final List<ApiUlink> stock;
  final ApiCompany? selectedCompany;
  final Future<List<ApiUlink>>? assignedUlinks;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final ValueChanged<ApiCompany> onCompanySelected;
  final void Function(ApiCompany company, ApiUlink stock) onAttachFlash;
  final void Function(ApiUlink ulink, List<ApiUlink> companyUlinks)
  onUnflashCompleted;
  final VoidCallback onRetryAssigned;

  Future<void> _pickCompany(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Theme(
        data: Theme.of(context),
        child: SearchablePickerBottomSheet<ApiCompany>(
          title: 'Select Company',
          items: companies,
          labelFor: (company) => company.cName,
          onSelected: (company) {
            Navigator.pop(sheetContext);
            onCompanySelected(company);
          },
        ),
      ),
    );
  }

  Future<void> _pickStockUlink(BuildContext context, ApiCompany company) async {
    final future = assignedUlinks;
    if (future == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Theme(
        data: Theme.of(context),
        child: _StockUlinkPicker(
          stock: stock,
          assignedUlinks: future,
          onRetry: onRetryAssigned,
          onSelected: (ulink) {
            Navigator.pop(sheetContext);
            onAttachFlash(company, ulink);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final company = selectedCompany;
    return ListView(
      key: const PageStorageKey('company-ulink-management-scroll'),
      padding: const EdgeInsets.fromLTRB(
        AppTokens.s16,
        AppTokens.s16,
        AppTokens.s16,
        AppTokens.s24,
      ),
      children: [
        Text(
          'Company Ulink Management',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: AppTokens.s4),
        Text(
          'Review assigned Ulinks or choose a Ulink for the existing Flash flow.',
          style: TextStyle(
            color: Theme.of(context).extension<UlinkThemeTokens>()!.textMuted,
          ),
        ),
        const SizedBox(height: AppTokens.s16),
        PickerField(
          key: const Key('management-company-picker'),
          label: 'Choose an authorized Company',
          value: company?.cName,
          enabled: true,
          onTap: () => _pickCompany(context),
        ),
        const SizedBox(height: AppTokens.s12),
        AttachMoreUlinksButton(
          key: const Key('attach-more-ulinks'),
          companyName: company?.cName,
          onPressed: company == null
              ? null
              : () => _pickStockUlink(context, company),
        ),
        if (company == null) ...[
          const SizedBox(height: AppTokens.s8),
          Text(
            'Select a company to attach a Ulink.',
            style: TextStyle(
              color: Theme.of(context).extension<UlinkThemeTokens>()!.textMuted,
            ),
          ),
        ],
        const SizedBox(height: AppTokens.s24),
        if (company == null)
          const AppCard(
            child: EmptyState(
              icon: Icons.business_outlined,
              message: 'Select a Company to manage its Ulinks.',
            ),
          )
        else
          _CompanyUlinkManagementLists(
            company: company,
            assignedUlinks: assignedUlinks,
            session: session,
            repository: repository,
            loginPreferences: loginPreferences,
            onUnflashCompleted: onUnflashCompleted,
            onRetryAssigned: onRetryAssigned,
          ),
      ],
    );
  }
}

class _CompanyUlinkManagementLists extends StatelessWidget {
  const _CompanyUlinkManagementLists({
    required this.company,
    required this.assignedUlinks,
    required this.session,
    required this.repository,
    required this.loginPreferences,
    required this.onUnflashCompleted,
    required this.onRetryAssigned,
  });

  final ApiCompany company;
  final Future<List<ApiUlink>>? assignedUlinks;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final void Function(ApiUlink ulink, List<ApiUlink> companyUlinks)
  onUnflashCompleted;
  final VoidCallback onRetryAssigned;

  @override
  Widget build(BuildContext context) {
    final future = assignedUlinks;
    if (future == null) return const AppCard(child: SkeletonBox(height: 96));
    return FutureBuilder<List<ApiUlink>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AppCard(
            padding: EdgeInsets.all(AppTokens.s12),
            child: Column(
              children: [
                SkeletonBox(),
                SizedBox(height: AppTokens.s8),
                SkeletonBox(),
              ],
            ),
          );
        }
        if (snapshot.hasError) {
          return AppCard(child: ErrorState(onRetry: onRetryAssigned));
        }
        final assigned = _uniqueByUcode(snapshot.data ?? const <ApiUlink>[]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: 'Assigned Ulinks — ${company.cName}'),
            const SizedBox(height: AppTokens.s8),
            if (assigned.isEmpty)
              const AppCard(
                child: EmptyState(
                  icon: Icons.hub_outlined,
                  message: 'No Ulinks are assigned to this Company.',
                ),
              ),
            ...assigned.map(
              (ulink) => Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s8),
                child: AssignedUlinkRow(
                  ulink: ulink,
                  trailing: ulink.uif == true
                      ? UnflashDetachAction(
                          company: company,
                          ulink: ulink,
                          session: session,
                          repository: repository,
                          loginPreferences: loginPreferences,
                          onCompleted: (companyUlinks) =>
                              onUnflashCompleted(ulink, companyUlinks),
                        )
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class AssignedUlinkRow extends StatelessWidget {
  const AssignedUlinkRow({super.key, required this.ulink, this.trailing});

  final ApiUlink ulink;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(AppTokens.s12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ulink.uCode, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTokens.s4),
              UlinkStatusChip(flashed: ulink.uif == true),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

class StockUlinkRow extends StatelessWidget {
  const StockUlinkRow({
    super.key,
    required this.ulink,
    required this.company,
    required this.onAttachFlash,
  });

  final ApiUlink ulink;
  final ApiCompany company;
  final VoidCallback onAttachFlash;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(AppTokens.s12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ulink.uCode, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTokens.s4),
              const StatusChip(
                label: 'Stock · Not flashed',
                icon: Icons.inventory_2_outlined,
              ),
            ],
          ),
        ),
        AttachFlashAction(
          ulink: ulink,
          company: company,
          onPressed: onAttachFlash,
        ),
      ],
    ),
  );
}

class UlinkStatusChip extends StatelessWidget {
  const UlinkStatusChip({super.key, required this.flashed});

  final bool flashed;

  @override
  Widget build(BuildContext context) => StatusChip(
    label: flashed ? 'Flashed' : 'Not flashed',
    icon: flashed ? Icons.check_circle_outline : Icons.pending_outlined,
    color: flashed
        ? Theme.of(context).extension<UlinkThemeTokens>()!.success
        : Theme.of(context).extension<UlinkThemeTokens>()!.warning,
  );
}

class AttachFlashAction extends StatelessWidget {
  const AttachFlashAction({
    super.key,
    required this.ulink,
    required this.company,
    required this.onPressed,
  });

  final ApiUlink ulink;
  final ApiCompany company;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Flash and attach ${ulink.uCode} to ${company.cName}',
    button: true,
    child: IconButton(
      key: Key('attach-flash-${ulink.uid}'),
      tooltip: 'Flash and attach',
      onPressed: onPressed,
      icon: const Icon(Icons.add_link),
    ),
  );
}

class UnflashDetachAction extends StatelessWidget {
  const UnflashDetachAction({
    super.key,
    required this.company,
    required this.ulink,
    required this.session,
    required this.repository,
    required this.loginPreferences,
    required this.onCompleted,
  });

  final ApiCompany company;
  final ApiUlink ulink;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final ValueChanged<List<ApiUlink>> onCompleted;

  @override
  Widget build(BuildContext context) => UlinkUnflashAction(
    company: company,
    ulink: ulink,
    session: session,
    repository: repository,
    loginPreferences: loginPreferences,
    onCompleted: onCompleted,
    presentation: UlinkUnflashPresentation.detachIcon,
    semanticLabel: 'Unflash and detach ${ulink.uCode} from ${company.cName}',
    confirmationMessage:
        'Are you sure you want to detach Ulink ${ulink.uCode} from ${company.cName}? It will be unflashed and returned to Ulink stock.',
    confirmationActionLabel: 'Detach',
  );
}

List<ApiUlink> _uniqueByUcode(List<ApiUlink> ulinks) {
  final seen = <String>{};
  return ulinks.where((ulink) => seen.add(ulink.uCode)).toList(growable: false);
}

class _StockUlinkPicker extends StatelessWidget {
  const _StockUlinkPicker({
    required this.stock,
    required this.assignedUlinks,
    required this.onRetry,
    required this.onSelected,
  });

  final List<ApiUlink> stock;
  final Future<List<ApiUlink>> assignedUlinks;
  final VoidCallback onRetry;
  final ValueChanged<ApiUlink> onSelected;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ApiUlink>>(
    future: assignedUlinks,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SafeArea(
          child: Padding(
            padding: EdgeInsets.all(AppTokens.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SkeletonBox(),
                SizedBox(height: AppTokens.s8),
                SkeletonBox(),
              ],
            ),
          ),
        );
      }
      if (snapshot.hasError) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.s24),
            child: ErrorState(
              onRetry: () {
                Navigator.pop(context);
                onRetry();
              },
            ),
          ),
        );
      }
      final assignedCodes = (snapshot.data ?? const <ApiUlink>[])
          .map((ulink) => ulink.uCode)
          .toSet();
      final eligible = _uniqueByUcode(
        stock
            .where(
              (ulink) =>
                  ulink.uif != true && !assignedCodes.contains(ulink.uCode),
            )
            .toList(),
      );
      if (eligible.isEmpty) {
        return const SafeArea(
          child: Padding(
            padding: EdgeInsets.all(AppTokens.s24),
            child: EmptyState(
              icon: Icons.inventory_2_outlined,
              message: 'No eligible Ulinks are in stock.',
            ),
          ),
        );
      }
      return SearchablePickerBottomSheet<ApiUlink>(
        title: 'Select a Ulink to attach',
        items: eligible,
        labelFor: (ulink) => ulink.uCode,
        onSelected: onSelected,
      );
    },
  );
}
