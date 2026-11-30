import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../models/ulink_api_models.dart';
import '../../../../services/ulink_api_repository.dart';
import '../../../../services/ulink_flash_workflow.dart';
import '../../../../services/ulink_login_preferences.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/unflash_ulink_action.dart';

class ProvisionScreen extends StatelessWidget {
  const ProvisionScreen({
    super.key,
    required this.companies,
    required this.selectedCompany,
    required this.selectedStock,
    required this.selectedStockIsAttachCandidate,
    required this.selectedAppType,
    required this.flashStage,
    required this.flashError,
    required this.settingsAvailable,
    required this.assignedUlinks,
    required this.session,
    required this.repository,
    this.loginPreferences,
    required this.onCompanySelected,
    required this.onStockSelected,
    required this.onAppTypeSelected,
    required this.onFlash,
    required this.onOpenSettings,
    required this.onAssignedChanged,
    required this.onUnflashCompleted,
    required this.onRetryAssigned,
  });

  final List<ApiCompany> companies;
  final ApiCompany? selectedCompany;
  final ApiUlink? selectedStock;
  final bool selectedStockIsAttachCandidate;
  final UlinkAppType? selectedAppType;
  final UlinkFlashStage? flashStage;
  final String? flashError;
  final bool settingsAvailable;
  final Future<List<ApiUlink>>? assignedUlinks;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final ValueChanged<ApiCompany> onCompanySelected;
  final ValueChanged<ApiUlink> onStockSelected;
  final ValueChanged<UlinkAppType> onAppTypeSelected;
  final VoidCallback onFlash;
  final VoidCallback onOpenSettings;
  final ValueChanged<List<ApiUlink>> onAssignedChanged;
  final void Function(ApiUlink ulink, List<ApiUlink> companyUlinks)
  onUnflashCompleted;
  final VoidCallback onRetryAssigned;

  bool get _locked => flashStage != null;
  bool get _canFlash =>
      !_locked &&
      selectedCompany != null &&
      selectedStock != null &&
      selectedAppType != null;

  Future<void> _pickCompany(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Theme(
        data: Theme.of(context),
        child: SearchablePickerBottomSheet<ApiCompany>(
          title: 'Select company',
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

  Future<void> _pickAssignedUlink(BuildContext context) async {
    final future = assignedUlinks;
    if (future == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Theme(
        data: Theme.of(context),
        child: _AssignedUlinkPicker(
          assignedUlinks: future,
          onRetry: onRetryAssigned,
          onSelected: (ulink) {
            Navigator.pop(sheetContext);
            onStockSelected(ulink);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: ListView(
          key: const PageStorageKey('ulink-provision-scroll'),
          padding: const EdgeInsets.fromLTRB(
            AppTokens.s16,
            AppTokens.s16,
            AppTokens.s16,
            AppTokens.s16,
          ),
          children: [
            Text(
              'Provision a Ulink',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppTokens.s4),
            Text(
              'Factory device must advertise as ULINK.',
              style: TextStyle(
                color: Theme.of(
                  context,
                ).extension<UlinkThemeTokens>()!.textMuted,
              ),
            ),
            const SizedBox(height: AppTokens.s16),
            StepCard(
              number: 1,
              title: 'Company',
              unlocked: !_locked,
              completed: selectedCompany != null,
              summary: selectedCompany?.cName,
              child: PickerField(
                key: const Key('provision-company-picker'),
                label: 'Choose an authorized company',
                value: selectedCompany?.cName,
                enabled: !_locked,
                onTap: () => _pickCompany(context),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            StepCard(
              number: 2,
              title: 'Ulink',
              unlocked: selectedCompany != null && !_locked,
              completed: selectedStock != null,
              summary: selectedStock?.uCode,
              child: PickerField(
                key: const Key('provision-stock-picker'),
                label: 'Ulink assigned to this Company (not flashed)',
                value: selectedStock?.uCode,
                enabled:
                    selectedCompany != null &&
                    !_locked &&
                    !selectedStockIsAttachCandidate,
                onTap: () => _pickAssignedUlink(context),
              ),
            ),
            if (selectedCompany != null && selectedStock == null) ...[
              const SizedBox(height: AppTokens.s8),
              _ProvisionCandidateHint(assignedUlinks: assignedUlinks),
            ] else if (selectedStockIsAttachCandidate) ...[
              const SizedBox(height: AppTokens.s8),
              Text(
                'Selected from Ulinks In Stock. It will be attached after Flash completes.',
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).extension<UlinkThemeTokens>()!.textMuted,
                ),
              ),
            ],
            const SizedBox(height: AppTokens.s12),
            StepCard(
              number: 3,
              title: 'Deployment type',
              unlocked:
                  selectedCompany != null && selectedStock != null && !_locked,
              completed: selectedAppType != null,
              summary: selectedAppType?.label,
              child: Row(
                children: [
                  SelectableOptionCard(
                    key: const Key('provision-app-type-demo'),
                    title: 'Demo',
                    icon: Icons.science_outlined,
                    selected: selectedAppType == UlinkAppType.demo,
                    onTap:
                        selectedCompany != null &&
                            selectedStock != null &&
                            !_locked
                        ? () => onAppTypeSelected(UlinkAppType.demo)
                        : null,
                  ),
                  const SizedBox(width: AppTokens.s8),
                  SelectableOptionCard(
                    key: const Key('provision-app-type-live'),
                    title: 'Live',
                    icon: Icons.rocket_launch_outlined,
                    selected: selectedAppType == UlinkAppType.live,
                    onTap:
                        selectedCompany != null &&
                            selectedStock != null &&
                            !_locked
                        ? () => onAppTypeSelected(UlinkAppType.live)
                        : null,
                  ),
                ],
              ),
            ),
            if (flashStage != null ||
                flashError != null ||
                settingsAvailable) ...[
              const SizedBox(height: AppTokens.s16),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: AppCard(
                  key: ValueKey('$flashStage-$flashError-$settingsAvailable'),
                  accent:
                      flashError == null &&
                      (flashStage != null || settingsAvailable),
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Flash status',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppTokens.s12),
                      if (flashError != null)
                        Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            const SizedBox(width: AppTokens.s8),
                            Expanded(child: Text(flashError!)),
                          ],
                        )
                      else if (settingsAvailable)
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              color: Theme.of(
                                context,
                              ).extension<UlinkThemeTokens>()!.success,
                            ),
                            const SizedBox(width: AppTokens.s8),
                            const Text('Ulink provisioned'),
                          ],
                        )
                      else ...[
                        const LinearProgressIndicator(),
                        const SizedBox(height: AppTokens.s12),
                        Text(flashStage?.label ?? 'Preparing Ulink'),
                      ],
                      if (settingsAvailable) ...[
                        const SizedBox(height: AppTokens.s12),
                        PrimaryActionButton(
                          label: 'Open Ulink Settings',
                          icon: Icons.settings_bluetooth,
                          onPressed: onOpenSettings,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppTokens.s24),
            const SectionHeader(
              title: 'Assigned Ulinks',
              subtitle: 'Available assigned records for the selected company',
            ),
            const SizedBox(height: AppTokens.s8),
            _AssignedUlinks(
              company: selectedCompany,
              ulinks: assignedUlinks,
              session: session,
              repository: repository,
              loginPreferences: loginPreferences,
              onChanged: onAssignedChanged,
              onUnflashCompleted: onUnflashCompleted,
              onRetry: onRetryAssigned,
            ),
          ],
        ),
      ),
      SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(
          AppTokens.s16,
          AppTokens.s8,
          AppTokens.s16,
          AppTokens.s8,
        ),
        child: PrimaryActionButton(
          key: const Key('flash-new-ulink'),
          label: flashStage != null ? flashStage!.label : 'Flash New Ulink',
          loading: flashStage != null,
          onPressed: _canFlash ? onFlash : null,
        ),
      ),
    ],
  );
}

class _AssignedUlinks extends StatelessWidget {
  const _AssignedUlinks({
    required this.company,
    required this.ulinks,
    required this.session,
    required this.repository,
    required this.loginPreferences,
    required this.onChanged,
    required this.onUnflashCompleted,
    required this.onRetry,
  });

  final ApiCompany? company;
  final Future<List<ApiUlink>>? ulinks;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final ValueChanged<List<ApiUlink>> onChanged;
  final void Function(ApiUlink ulink, List<ApiUlink> companyUlinks)
  onUnflashCompleted;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (company == null) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.business_outlined,
          message: 'Select a Company to see its Ulinks.',
        ),
      );
    }
    final future = ulinks;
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
          return AppCard(child: ErrorState(onRetry: onRetry));
        }
        final items = snapshot.data ?? const <ApiUlink>[];
        if (items.isEmpty) {
          return const AppCard(
            child: EmptyState(
              icon: Icons.hub_outlined,
              message: 'No Ulinks are assigned to this Company.',
            ),
          );
        }
        return Column(
          children: items
              .map(
                (ulink) => Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.s8),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppTokens.s12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ulink.uCode,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            StatusChip(
                              label: ulink.uif == true
                                  ? 'Flashed'
                                  : 'Not flashed',
                              icon: ulink.uif == true
                                  ? Icons.check_circle_outline
                                  : Icons.pending_outlined,
                              color: ulink.uif == true
                                  ? Theme.of(
                                      context,
                                    ).extension<UlinkThemeTokens>()!.success
                                  : Theme.of(
                                      context,
                                    ).extension<UlinkThemeTokens>()!.warning,
                            ),
                          ],
                        ),
                        if (ulink.uif == true) ...[
                          const SizedBox(height: AppTokens.s12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: UlinkUnflashAction(
                              company: company!,
                              ulink: ulink,
                              session: session,
                              repository: repository,
                              loginPreferences: loginPreferences,
                              onCompleted: (companyUlinks) =>
                                  onUnflashCompleted(ulink, companyUlinks),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _ProvisionCandidateHint extends StatelessWidget {
  const _ProvisionCandidateHint({required this.assignedUlinks});

  final Future<List<ApiUlink>>? assignedUlinks;

  @override
  Widget build(BuildContext context) {
    final future = assignedUlinks;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<List<ApiUlink>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTokens.s4),
            child: LinearProgressIndicator(),
          );
        }
        if (snapshot.hasError) return const SizedBox.shrink();
        final eligible = _eligibleAssignedUlinks(
          snapshot.data ?? const <ApiUlink>[],
        );
        if (eligible.isNotEmpty) return const SizedBox.shrink();
        return const Text(
          'No unflashed Ulinks are assigned to this Company. Select a Ulink from stock using Attach / Flash first.',
        );
      },
    );
  }
}

class _AssignedUlinkPicker extends StatelessWidget {
  const _AssignedUlinkPicker({
    required this.assignedUlinks,
    required this.onRetry,
    required this.onSelected,
  });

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
      final eligible = _eligibleAssignedUlinks(
        snapshot.data ?? const <ApiUlink>[],
      );
      if (eligible.isEmpty) {
        return const SafeArea(
          child: Padding(
            padding: EdgeInsets.all(AppTokens.s24),
            child: EmptyState(
              icon: Icons.inventory_2_outlined,
              message:
                  'No unflashed Ulinks are assigned to this Company. Select a Ulink from stock using Attach / Flash first.',
            ),
          ),
        );
      }
      return SearchablePickerBottomSheet<ApiUlink>(
        title: 'Select assigned Ulink',
        items: eligible,
        labelFor: (ulink) => ulink.uCode,
        onSelected: onSelected,
      );
    },
  );
}

List<ApiUlink> _eligibleAssignedUlinks(List<ApiUlink> ulinks) {
  final seen = <String>{};
  return ulinks
      .where((ulink) => ulink.uif != true)
      .where((ulink) => seen.add(ulink.uCode))
      .toList(growable: false);
}
