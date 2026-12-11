import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../models/ulink_api_models.dart';
import '../../../../services/ulink_api_repository.dart';
import '../../../../services/ulink_login_preferences.dart';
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
          company: company,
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
        Semantics(
          label: company == null
              ? 'Ulink assignment status: select a company'
              : 'Ulink assignment status: managing ${company.cName}',
          child: AppCard(
            accent: company != null,
            padding: const EdgeInsets.all(AppTokens.s16),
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
                  child: const Icon(Icons.link_outlined, color: Colors.white),
                ),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Company Ulink Management',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppTokens.s4),
                      Text(
                        'Review assigned Ulinks or choose a Ulink for the existing Flash flow.',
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
                Flexible(
                  child: StatusChip(
                    label: company == null ? 'Select company' : 'Assigned',
                    icon: company == null
                        ? Icons.business_outlined
                        : Icons.check_circle_outline,
                    color: company == null
                        ? null
                        : Theme.of(context).extension<UlinkThemeTokens>()!.success,
                  ),
                ),
              ],
            ),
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
        Semantics(
          label: company == null
              ? 'Attach more Ulinks'
              : 'Attach more Ulinks to ${company.cName}',
          button: true,
          enabled: company != null,
          child: PrimaryActionButton(
            key: const Key('attach-more-ulinks'),
            label: 'Attach More Ulinks',
            icon: Icons.add_link_outlined,
            onPressed: company == null
                ? null
                : () => _pickStockUlink(context, company),
          ),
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
    solid: true,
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
    solid: true,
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
        Padding(
          padding: const EdgeInsets.only(left: AppTokens.s12),
          child: AttachFlashAction(
            ulink: ulink,
            company: company,
            onPressed: onAttachFlash,
          ),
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
    child: SizedBox(
      width: 48,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFF7BAA), Color(0xFF8955D9)],
          ),
          borderRadius: BorderRadius.circular(AppTokens.r16),
        ),
        child: IconButton(
          key: Key('attach-flash-${ulink.uid}'),
          tooltip: 'Flash and attach',
          color: Colors.white,
          onPressed: onPressed,
          icon: const Icon(Icons.add_link),
        ),
      ),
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
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: .44),
      borderRadius: BorderRadius.circular(AppTokens.r12),
      border: Border.all(
        color: Theme.of(context).colorScheme.error.withValues(alpha: .45),
      ),
    ),
    child: UlinkUnflashAction(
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
    ),
  );
}

List<ApiUlink> _uniqueByUcode(List<ApiUlink> ulinks) {
  final seen = <String>{};
  return ulinks.where((ulink) => seen.add(ulink.uCode)).toList(growable: false);
}

class _StockUlinkPicker extends StatefulWidget {
  const _StockUlinkPicker({
    required this.company,
    required this.stock,
    required this.assignedUlinks,
    required this.onRetry,
    required this.onSelected,
  });

  final ApiCompany company;
  final List<ApiUlink> stock;
  final Future<List<ApiUlink>> assignedUlinks;
  final VoidCallback onRetry;
  final ValueChanged<ApiUlink> onSelected;

  @override
  State<_StockUlinkPicker> createState() => _StockUlinkPickerState();
}

class _StockUlinkPickerState extends State<_StockUlinkPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ApiUlink>>(
    future: widget.assignedUlinks,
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
                widget.onRetry();
              },
            ),
          ),
        );
      }
      final assignedCodes = (snapshot.data ?? const <ApiUlink>[])
          .map((ulink) => ulink.uCode)
          .toSet();
      final eligible = _uniqueByUcode(
        widget.stock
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
      final normalized = _query.trim().toLowerCase();
      final matching = eligible
          .where((ulink) => ulink.uCode.toLowerCase().contains(normalized))
          .toList(growable: false);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.s16,
            AppTokens.s16,
            AppTokens.s16,
            AppTokens.s24,
          ),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .68,
            child: Column(
              children: [
                const AppCard(
                  padding: EdgeInsets.all(AppTokens.s12),
                  child: Row(
                    children: [
                      Icon(Icons.inventory_2_outlined),
                      SizedBox(width: AppTokens.s8),
                      Text('Select a Ulink to attach'),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  autofocus: true,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search',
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
                const SizedBox(height: AppTokens.s12),
                Expanded(
                  child: matching.isEmpty
                      ? const EmptyState(
                          icon: Icons.search_off_outlined,
                          message: 'No matching items found.',
                        )
                      : ListView.separated(
                          itemCount: matching.length,
                          separatorBuilder: (_, _) => const SizedBox(
                            height: AppTokens.s8,
                          ),
                          itemBuilder: (_, index) {
                            final ulink = matching[index];
                            return Semantics(
                              label:
                                  'Flash and attach ${ulink.uCode} to ${widget.company.cName}',
                              button: true,
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => widget.onSelected(ulink),
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.r20,
                                  ),
                                  child: StockUlinkRow(
                                    ulink: ulink,
                                    company: widget.company,
                                    onAttachFlash: () =>
                                        widget.onSelected(ulink),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
