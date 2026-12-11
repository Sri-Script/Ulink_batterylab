import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/theme_controller.dart';
import '../features/ulink_dashboard/presentation/dashboard_shell.dart';
import '../features/ulink_dashboard/presentation/widgets/unflash_ulink_action.dart';
import '../models/ulink_api_models.dart';
import '../services/acknowledgement_sound_service.dart';
import '../services/ulink_api_repository.dart';
import '../services/ulink_ble_provisioning_client.dart';
import '../services/ulink_flash_workflow.dart';
import '../services/ulink_login_preferences.dart';
import '../services/ulink_unflash_workflow.dart';
import 'ulink_device_picker_screen.dart';
import 'ulink_login_screen.dart';
import 'ulink_wifi_provisioning_screen.dart';

List<ApiUlink> _uniqueByUcode(List<ApiUlink> ulinks) {
  final seen = <String>{};
  return ulinks.where((ulink) => seen.add(ulink.uCode)).toList(growable: false);
}

class ApiSiDashboardScreen extends StatefulWidget {
  const ApiSiDashboardScreen({
    super.key,
    required this.login,
    required this.repository,
    this.loginPreferences,
    @visibleForTesting this.flashWorkflowBuilder,
  });
  final ApiLoginResult login;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  final UlinkFlashWorkflow Function()? flashWorkflowBuilder;
  @override
  State<ApiSiDashboardScreen> createState() => _ApiSiDashboardScreenState();
}

class _ApiSiDashboardScreenState extends State<ApiSiDashboardScreen> {
  late ApiLoginResult _login = widget.login;
  bool _refreshing = false;
  ApiCompany? _selectedCompany;
  ApiUlink? _selectedStock;
  bool _selectedStockIsAttachCandidate = false;
  UlinkAppType? _selectedAppType;
  UlinkFlashStage? _flashStage;
  UlinkSettingsClient? _flashedSettingsClient;
  String? _flashError;
  Future<List<ApiUlink>>? _companyUlinks;

  static const _testUcode = String.fromEnvironment('ULINK_TEST_UCODE');

  @override
  void initState() {
    super.initState();
    _selectDevelopmentTestUcodeIfAvailable();
  }

  void _selectDevelopmentTestUcodeIfAvailable() {
    if (kReleaseMode || _testUcode.isEmpty || _selectedStock != null) return;
    for (final ulink in _eligibleStock) {
      if (ulink.uCode == _testUcode) {
        _selectedStock = ulink;
        return;
      }
    }
  }

  List<ApiUlink> get _eligibleStock => _uniqueByUcode(
    _login.ulinksInStock
        .where((ulink) => ulink.uif != true)
        .where((ulink) => UlinkFlashProtocol.isValidUcode(ulink.uCode))
        .toList(),
  );

  bool get _canFlash =>
      !_refreshing &&
      _flashStage == null &&
      _selectedCompany != null &&
      _selectedStock != null &&
      _selectedAppType != null;

  Future<bool> _refreshLoginData() async {
    final password = await _askForPassword(context);
    if (password == null || !mounted) return false;
    setState(() => _refreshing = true);
    try {
      final username =
          await (widget.loginPreferences ??
                  SharedPreferencesUlinkLoginPreferences())
              .readUsername() ??
          _login.session.userName;
      final refreshed = await widget.repository.login(
        username: username,
        password: password,
      );
      if (mounted) {
        final selectedStockId = _selectedStock?.uid;
        final selectedStockWasAttachCandidate = _selectedStockIsAttachCandidate;
        final selectedCompanyId = _selectedCompany?.cid;
        setState(() {
          _login = refreshed;
          _selectedStock = selectedStockWasAttachCandidate
              ? _stockWithId(selectedStockId)
              : null;
          _selectedStockIsAttachCandidate =
              selectedStockWasAttachCandidate && _selectedStock != null;
          _selectedCompany = _companyWithId(selectedCompanyId);
          _companyUlinks = _selectedCompany == null
              ? null
              : _loadCompanyUlinks(_selectedCompany!);
          _selectDevelopmentTestUcodeIfAvailable();
        });
      }
      return true;
    } on UlinkApiException catch (error) {
      if (mounted) _showError(error.message);
      return false;
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  ApiUlink? _stockWithId(String? uid) {
    if (uid == null) return null;
    for (final stock in _eligibleStock) {
      if (stock.uid == uid) return stock;
    }
    return null;
  }

  ApiCompany? _companyWithId(String? cid) {
    if (cid == null) return null;
    for (final company in _login.companies) {
      if (company.cid == cid) return company;
    }
    return null;
  }

  Future<void> _logout() async {
    await widget.repository.logout();
    if (mounted) {
      await Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const UlinkLoginScreen()),
        (route) => route.isFirst,
      );
    }
  }

  void _showError(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Theme.of(context).colorScheme.error,
    ),
  );

  Future<void> _flashSelectedUlink() async {
    final company = _selectedCompany;
    final stock = _selectedStock;
    final appType = _selectedAppType;
    if (company == null || stock == null || appType == null) return;
    final selection = UlinkFlashSelection(
      session: _login.session,
      company: company,
      stockUlink: stock,
      appType: appType,
    );
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => Theme(
            data: _dashboardTheme(context),
            child: AlertDialog(
              title: const Text('Flash Ulink?'),
              content: Text(
                'Company: ${company.cName}\n'
                'Ulink UCode: ${stock.uCode}\n'
                'Ulink ID / UID: ${stock.uid}\n'
                'Deployment type: ${appType.label}\n\n'
                'Warning: UCode flashing is write-once unless explicitly unflashed.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Flash'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _flashError = null;
      _flashStage = UlinkFlashStage.checkingApiConnection;
    });
    final workflow =
        widget.flashWorkflowBuilder?.call() ??
        UlinkFlashWorkflow(
          ble: FlutterUlinkFlashBleGateway(),
          api: UlinkRepositoryFlashGateway(widget.repository),
        );
    try {
      final result = await workflow.run(
        selection,
        onProgress: (stage) {
          if (mounted) setState(() => _flashStage = stage);
        },
      );
      if (!mounted) {
        await result.settingsClient.disconnect();
        return;
      }
      setState(() {
        _flashedSettingsClient = result.settingsClient;
        _selectedStock = null;
        _selectedStockIsAttachCandidate = false;
        _selectedAppType = null;
        _companyUlinks = Future<List<ApiUlink>>.value(result.companyUlinks);
      });
      await const AcknowledgementSoundService().play();
      await _refreshAfterWorkflow(
        company: company,
        ulink: stock,
        shouldBeAssignedAndFlashed: true,
      );
    } on UlinkFlashException catch (error) {
      if (mounted) setState(() => _flashError = error.message);
      if (error.serverAssignmentSaved) {
        if (mounted) {
          setState(() {
            _selectedStock = null;
            _selectedStockIsAttachCandidate = false;
            _selectedAppType = null;
          });
        }
        await _refreshAfterWorkflow(
          company: company,
          ulink: stock,
          shouldBeAssignedAndFlashed: true,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _flashError =
              (_flashStage ?? UlinkFlashStage.checkingApiConnection)
                  .failureMessage,
        );
      }
    } finally {
      if (mounted && _flashedSettingsClient == null) {
        setState(() => _flashStage = null);
      }
    }
  }

  Future<void> _openFlashedSettings() async {
    final client = _flashedSettingsClient;
    if (client == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UlinkWifiProvisioningScreen(client: client),
      ),
    );
    if (mounted) setState(() => _flashedSettingsClient = null);
  }

  @override
  void dispose() {
    _flashedSettingsClient?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assignedCount = _login.companies.fold<int>(
      0,
      (total, company) => total + (company.uCount ?? 0),
    );
    return DashboardShell(
      companies: _login.companies,
      stock: _eligibleStock,
      assignedCount: assignedCount,
      selectedCompany: _selectedCompany,
      selectedStock: _selectedStock,
      selectedStockIsAttachCandidate: _selectedStockIsAttachCandidate,
      selectedAppType: _selectedAppType,
      flashStage: _flashStage,
      flashError: _flashError,
      settingsAvailable: _flashedSettingsClient != null,
      assignedUlinks: _companyUlinks,
      session: _login.session,
      repository: widget.repository,
      loginPreferences: widget.loginPreferences,
      onRefresh: () async {
        await _refreshLoginData();
      },
      onLogout: _logout,
      onOpenSettings: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UlinkDevicePickerScreen(
            loginPreferences: widget.loginPreferences,
          ),
        ),
      ),
      onOpenCompany: (company) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ApiCompanyUlinksScreen(
            company: company,
            session: _login.session,
            repository: widget.repository,
            loginPreferences: widget.loginPreferences,
          ),
        ),
      ),
      onCompanySelected: _selectCompany,
      onStockSelected: (stock) => setState(() {
        _selectedStock = stock;
        _selectedStockIsAttachCandidate = false;
      }),
      onAppTypeSelected: (type) => setState(() => _selectedAppType = type),
      onFlash: _flashSelectedUlink,
      onOpenFlashedSettings: _openFlashedSettings,
      onAssignedChanged: _setAssignedUlinks,
      onUnflashCompleted: _handleUnflashCompleted,
      onRetryAssigned: _reloadSelectedCompany,
      onAttachFlash: _startAttachFlash,
    );
  }

  void _selectCompany(ApiCompany company) {
    setState(() {
      _selectedCompany = company;
      _selectedStock = null;
      _selectedStockIsAttachCandidate = false;
      _selectedAppType = null;
      _companyUlinks = _loadCompanyUlinks(company);
    });
  }

  void _startAttachFlash(ApiCompany company, ApiUlink stock) {
    final companyIsAlreadySelected = _selectedCompany?.cid == company.cid;
    setState(() {
      _selectedCompany = company;
      _selectedStock = stock;
      _selectedStockIsAttachCandidate = true;
      _selectedAppType = null;
      if (!companyIsAlreadySelected) {
        _companyUlinks = _loadCompanyUlinks(company);
      }
    });
  }

  Future<List<ApiUlink>> _loadCompanyUlinks(ApiCompany company) => widget
      .repository
      .getCompanyUlinks(userId: _login.session.userId, companyId: company.cid);

  void _setAssignedUlinks(List<ApiUlink> ulinks) {
    if (!mounted) return;
    setState(() {
      _companyUlinks = Future<List<ApiUlink>>.value(ulinks);
    });
  }

  Future<void> _handleUnflashCompleted(
    ApiUlink ulink,
    List<ApiUlink> companyUlinks,
  ) async {
    _setAssignedUlinks(companyUlinks);
    final company = _selectedCompany;
    if (company == null) return;
    await _refreshAfterWorkflow(
      company: company,
      ulink: ulink,
      shouldBeAssignedAndFlashed: false,
    );
  }

  Future<void> _refreshAfterWorkflow({
    required ApiCompany company,
    required ApiUlink ulink,
    required bool shouldBeAssignedAndFlashed,
  }) async {
    final refreshed = await _refreshLoginData();
    if (!mounted) return;
    if (!refreshed) {
      _reloadSelectedCompany();
      _showInfo(
        'The Ulink operation completed. Global stock and Company count verification is pending because dashboard refresh was cancelled.',
      );
      return;
    }
    final companyUlinks = _companyUlinks;
    if (companyUlinks == null) return;
    try {
      final latestCompanyUlinks = await companyUlinks;
      if (!mounted) return;
      setState(
        () =>
            _companyUlinks = Future<List<ApiUlink>>.value(latestCompanyUlinks),
      );
      final assignedAndFlashed = latestCompanyUlinks.any(
        (item) => item.uid == ulink.uid && item.uif == true,
      );
      final inStock = _eligibleStock.any((item) => item.uid == ulink.uid);
      final matchesExpectedState = shouldBeAssignedAndFlashed
          ? assignedAndFlashed && !inStock
          : !assignedAndFlashed && inStock;
      if (!matchesExpectedState) {
        _showInfo(
          'The Ulink operation completed, but the server lists did not update as expected. Refresh and contact the administrator if the issue continues.',
        );
      }
    } on UlinkApiException {
      if (mounted) {
        _showInfo(
          'The Ulink operation completed, but the server lists did not update as expected. Refresh and contact the administrator if the issue continues.',
        );
      }
    }
  }

  void _reloadSelectedCompany() {
    final company = _selectedCompany;
    if (company == null) return;
    setState(() => _companyUlinks = _loadCompanyUlinks(company));
  }

  void _showInfo(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  // ignore: unused_element
  Widget _legacyBuild(BuildContext context) {
    const charcoal = Color(0xFF0C1116);
    const navy = Color(0xFF111E2B);
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF36D6D0),
          brightness: Brightness.dark,
        ).copyWith(
          surface: const Color(0xFF15212B),
          surfaceContainerHighest: const Color(0xFF1D2B36),
          primary: const Color(0xFF45DCD5),
          secondary: const Color(0xFF80CBC4),
          error: const Color(0xFFFF8A80),
        );
    final assignedCount = _login.companies.fold<int>(
      0,
      (total, company) => total + (company.uCount ?? 0),
    );
    final hasFlashStatus =
        _flashStage != null ||
        _flashError != null ||
        _flashedSettingsClient != null;
    final selectedCompany = _selectedCompany;
    final assignedUlinks = selectedCompany == null
        ? const <ApiUlink>[]
        : _login.ulinks;

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: colors,
        scaffoldBackgroundColor: charcoal,
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        dividerColor: colors.outlineVariant,
      ),
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back',
          ),
          title: const Text('U-Link Dashboard'),
          actions: [
            IconButton(
              onPressed: _refreshing ? null : _refreshLoginData,
              icon: _refreshing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              tooltip: 'Refresh Session Data',
            ),
            IconButton(
              onPressed: _logout,
              icon: const Icon(Icons.logout),
              tooltip: 'Log out',
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.primary.withValues(alpha: .6)),
                ),
                icon: const Icon(Icons.bluetooth_connected),
                label: const Text('Connect to U-Link Settings'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UlinkDevicePickerScreen(
                      loginPreferences: widget.loginPreferences,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _DashboardSectionTitle(
                title: 'Overview',
                subtitle: 'Provisioning inventory at a glance',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Companies',
                      value: '${_login.companies.length}',
                      icon: Icons.apartment_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      label: 'In Stock',
                      value: '${_eligibleStock.length}',
                      icon: Icons.inventory_2_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      label: 'Assigned U-Links',
                      value: '$assignedCount',
                      icon: Icons.hub_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const _DashboardSectionTitle(
                title: 'Companies',
                subtitle: 'Open a company to view its U-Links and devices',
              ),
              const SizedBox(height: 8),
              if (_login.companies.isEmpty)
                const _DashboardCard(
                  child: _Empty(
                    'No companies are assigned to this System Integrator.',
                  ),
                ),
              ..._login.companies.map(
                (company) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _DashboardCard(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      minVerticalPadding: 12,
                      title: Text(company.cName),
                      subtitle: Text(
                        company.uCount == null
                            ? 'U-Link count unavailable'
                            : '${company.uCount} U-Links',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _StateChip(
                            label: _activeLabel(company.cia),
                            positive: company.cia == true,
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ApiCompanyUlinksScreen(
                            company: company,
                            session: _login.session,
                            repository: widget.repository,
                            loginPreferences: widget.loginPreferences,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _DashboardCard(
                child: ExpansionTile(
                  key: const Key('stock-ulinks-expansion'),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: const Text('Stock U-Links'),
                  subtitle: Text(
                    '${_login.ulinksInStock.length} available records',
                  ),
                  leading: const Icon(Icons.inventory_2_outlined),
                  children: [
                    if (_login.ulinksInStock.isEmpty)
                      const _Empty('No U-Links in stock.'),
                    ..._login.ulinksInStock.map(
                      (ulink) => _StockDashboardRow(ulink: ulink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              _DashboardCard(
                accent: true,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Provision a U-Link',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Factory device must advertise as ULINK.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text('1. Select company'),
                      const SizedBox(height: 8),
                      Semantics(
                        label: 'Select company',
                        child: DropdownButtonFormField<ApiCompany>(
                          key: const Key('provision-company-dropdown'),
                          initialValue: _selectedCompany,
                          decoration: const InputDecoration(
                            labelText: 'Company for this U-Link',
                            border: OutlineInputBorder(),
                          ),
                          items: _login.companies
                              .map(
                                (company) => DropdownMenuItem(
                                  value: company,
                                  child: Text(company.cName),
                                ),
                              )
                              .toList(),
                          onChanged: _flashStage == null
                              ? (company) =>
                                    setState(() => _selectedCompany = company)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('2. Select stock U-Link'),
                      const SizedBox(height: 8),
                      Semantics(
                        label: 'Select stock U-Link',
                        child: DropdownButtonFormField<ApiUlink>(
                          key: const Key('provision-stock-dropdown'),
                          initialValue: _selectedStock,
                          decoration: const InputDecoration(
                            labelText: 'U-Link In Stock (not flashed)',
                            border: OutlineInputBorder(),
                          ),
                          items: _eligibleStock
                              .map(
                                (ulink) => DropdownMenuItem(
                                  value: ulink,
                                  child: Text(
                                    ulink.uCode == _testUcode && !kReleaseMode
                                        ? '${ulink.uCode} (test)'
                                        : ulink.uCode,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _flashStage == null
                              ? (ulink) =>
                                    setState(() => _selectedStock = ulink)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('3. Select deployment type'),
                      const SizedBox(height: 4),
                      Semantics(
                        label: 'Select deployment type',
                        child: IgnorePointer(
                          ignoring: _flashStage != null,
                          child: RadioGroup<UlinkAppType>(
                            groupValue: _selectedAppType,
                            onChanged: (type) =>
                                setState(() => _selectedAppType = type),
                            child: Column(
                              children: [
                                RadioListTile<UlinkAppType>(
                                  key: const Key('provision-app-type-demo'),
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Demo'),
                                  value: UlinkAppType.demo,
                                ),
                                RadioListTile<UlinkAppType>(
                                  key: const Key('provision-app-type-live'),
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Live'),
                                  value: UlinkAppType.live,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        label: 'Flash New U-Link',
                        button: true,
                        child: FilledButton.icon(
                          key: const Key('flash-new-ulink'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: _canFlash ? _flashSelectedUlink : null,
                          icon: const Icon(Icons.flash_on_outlined),
                          label: const Text('Flash New U-Link'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasFlashStatus) ...[
                const SizedBox(height: 16),
                _FlashStatusPanel(
                  stage: _flashStage,
                  error: _flashError,
                  settingsClientAvailable: _flashedSettingsClient != null,
                  onOpenSettings: _flashedSettingsClient == null
                      ? null
                      : _openFlashedSettings,
                ),
              ],
              const SizedBox(height: 28),
              const _DashboardSectionTitle(
                title: 'Recent / assigned U-Links',
                subtitle: 'Available assigned records for the selected company',
              ),
              const SizedBox(height: 8),
              if (selectedCompany == null)
                const _DashboardCard(
                  child: _Empty(
                    'Select a company above to view available assigned U-Links.',
                  ),
                )
              else if (assignedUlinks.isEmpty)
                const _DashboardCard(
                  child: _Empty('No assigned U-Links were returned.'),
                )
              else
                ...assignedUlinks.map(
                  (ulink) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _DashboardCard(
                      child: _AssignedDashboardRow(
                        ulink: ulink,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ApiDevicesScreen(
                              company: selectedCompany,
                              ulink: ulink,
                              session: _login.session,
                              repository: widget.repository,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardSectionTitle extends StatelessWidget {
  const _DashboardSectionTitle({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 2),
      Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({required this.child, this.accent = false});
  final Widget child;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: accent
              ? colors.primary.withValues(alpha: .5)
              : colors.outlineVariant,
        ),
      ),
      child: child,
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _DashboardCard(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          const SizedBox(height: 14),
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    ),
  );
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.label, required this.positive});
  final String label;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = positive ? const Color(0xFF71D99B) : const Color(0xFFD0A15D);
    return Semantics(
      label: label,
      child: Chip(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        avatar: Icon(
          positive ? Icons.check_circle_outline : Icons.pause_circle_outline,
          size: 14,
          color: color,
        ),
        label: Text(label),
        labelStyle: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: color),
        side: BorderSide(color: color.withValues(alpha: .45)),
        backgroundColor: colors.surfaceContainerHighest,
      ),
    );
  }
}

class _StockDashboardRow extends StatelessWidget {
  const _StockDashboardRow({required this.ulink});
  final ApiUlink ulink;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const SizedBox(height: 8),
        Text(ulink.uCode, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        Text('Integration mode: ${ulink.udimC ?? ulink.udimI ?? 'Unknown'}'),
        Text('Maximum devices: ${ulink.umd ?? 'Unknown'}'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _StateChip(
              label: _activeLabel(ulink.uia),
              positive: ulink.uia == true,
            ),
            _StateChip(
              label: ulink.uif == true ? 'Flashed' : 'Not flashed',
              positive: ulink.uif == true,
            ),
          ],
        ),
      ],
    ),
  );
}

class _AssignedDashboardRow extends StatelessWidget {
  const _AssignedDashboardRow({required this.ulink, required this.onTap});
  final ApiUlink ulink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    minVerticalPadding: 12,
    title: Text(ulink.uCode),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          _StateChip(
            label: ulink.uif == true ? 'Flashed' : 'Not flashed',
            positive: ulink.uif == true,
          ),
          _StateChip(
            label: _activeLabel(ulink.uia),
            positive: ulink.uia == true,
          ),
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text('Devices: ${ulink.dCount ?? 'Unknown'}'),
          ),
        ],
      ),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class _FlashStatusPanel extends StatelessWidget {
  const _FlashStatusPanel({
    required this.stage,
    required this.error,
    required this.settingsClientAvailable,
    required this.onOpenSettings,
  });
  final UlinkFlashStage? stage;
  final String? error;
  final bool settingsClientAvailable;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final completed = stage == UlinkFlashStage.completed && error == null;
    return _DashboardCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Flash status',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (error != null) ...[
              Row(
                children: [
                  Icon(Icons.error_outline, color: colors.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(error!)),
                ],
              ),
            ] else if (completed) ...[
              const Row(
                children: [
                  Icon(Icons.check_circle_outline, color: Color(0xFF71D99B)),
                  SizedBox(width: 8),
                  Text('U-Link provisioned'),
                ],
              ),
            ] else ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Text(stage?.label ?? 'Preparing U-Link'),
            ],
            if (settingsClientAvailable) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onOpenSettings,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.settings_bluetooth),
                label: const Text('Open U-Link Settings'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ApiCompanyUlinksScreen extends StatefulWidget {
  const ApiCompanyUlinksScreen({
    super.key,
    required this.company,
    required this.session,
    required this.repository,
    this.loginPreferences,
  });
  final ApiCompany company;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  @override
  State<ApiCompanyUlinksScreen> createState() => _ApiCompanyUlinksScreenState();
}

class _ApiCompanyUlinksScreenState extends State<ApiCompanyUlinksScreen> {
  late Future<List<ApiUlink>> _ulinks = _load();
  Future<List<ApiUlink>> _load() => widget.repository.getCompanyUlinks(
    userId: widget.session.userId,
    companyId: widget.company.cid,
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      flexibleSpace: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-.48, -1.08),
            radius: 1.7,
            colors: [
              const Color(0xFFFF7BAA).withValues(alpha: .2),
              const Color(0xFF8955D9).withValues(alpha: .14),
              Colors.transparent,
            ],
            stops: const [0, .55, 1],
          ),
        ),
      ),
      title: Text(widget.company.cName),
    ),
    body: FutureBuilder<List<ApiUlink>>(
      future: _ulinks,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _CompanyUlinksFrame(
            company: widget.company,
            child: const Center(
              child: _CompanyGlassCard(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return _CompanyUlinksFrame(
            company: widget.company,
            child: Center(
              child: _CompanyGlassCard(
                child: _CompanyUlinksRetry(
                  error: _friendly(snapshot.error),
                  onRetry: () => setState(() => _ulinks = _load()),
                ),
              ),
            ),
          );
        }
        final ulinks = snapshot.data ?? const <ApiUlink>[];
        if (ulinks.isEmpty) {
          return _CompanyUlinksFrame(
            company: widget.company,
            child: const Center(
              child: _CompanyGlassCard(
                child: _CompanyUlinksEmpty(
                  'No U-Links are assigned to this company.',
                ),
              ),
            ),
          );
        }
        return _CompanyUlinksFrame(
          company: widget.company,
          count: ulinks.length,
          child: RefreshIndicator(
            onRefresh: () async => setState(() => _ulinks = _load()),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: ulinks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final ulink = ulinks[index];
                return _CompanyUlinkInventoryRow(
                  ulink: ulink,
                  onTap: () async {
                    final changed = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => ApiDevicesScreen(
                          company: widget.company,
                          ulink: ulink,
                          session: widget.session,
                          repository: widget.repository,
                          loginPreferences: widget.loginPreferences,
                        ),
                      ),
                    );
                    if (changed == true && mounted) {
                      setState(() => _ulinks = _load());
                    }
                  },
                );
              },
            ),
          ),
        );
      },
    ),
  );
}

class _CompanyUlinksFrame extends StatelessWidget {
  const _CompanyUlinksFrame({
    required this.company,
    required this.child,
    this.count,
  });

  final ApiCompany company;
  final Widget child;
  final int? count;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: _CompanyGlassCard(
          child: Semantics(
            label: count == null
                ? 'Company U-Link inventory for ${company.cName}'
                : 'Company U-Link inventory for ${company.cName}, $count U-Links',
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF7BAA), Color(0xFF8955D9)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.business_outlined, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        company.cName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        count == null
                            ? 'U-Link inventory'
                            : '$count U-Links assigned',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.hub_outlined),
              ],
            ),
          ),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

class _CompanyGlassCard extends StatelessWidget {
  const _CompanyGlassCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: child,
  );
}

class _CompanyUlinkInventoryRow extends StatelessWidget {
  const _CompanyUlinkInventoryRow({required this.ulink, required this.onTap});

  final ApiUlink ulink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Assigned U-Link ${ulink.uCode}, ${_activeLabel(ulink.uia)}, flashed ${_yesNo(ulink.uif)}',
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainerHigh.withValues(alpha: .94),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            leading: SizedBox(
              width: 88,
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary.withValues(
                      alpha: .28,
                    ),
                  ),
                ),
                child: Text(
                  ulink.uCode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontFamily: 'monospace',
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            title: const Text('U-Link'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    const _CompanyInventoryChip(
                      label: 'Assigned',
                      icon: Icons.link_outlined,
                    ),
                    _CompanyInventoryChip(
                      label: _activeLabel(ulink.uia),
                      icon: ulink.uia == true
                          ? Icons.check_circle_outline
                          : Icons.pause_circle_outline,
                      color: ulink.uia == true
                          ? const Color(0xFF2E9E6F)
                          : Theme.of(context).colorScheme.tertiary,
                    ),
                    _CompanyInventoryChip(
                      label: ulink.uif == true ? 'Flashed' : 'Not flashed',
                      icon: ulink.uif == true
                          ? Icons.bolt_outlined
                          : Icons.pending_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    'Integration mode: ${ulink.udimC ?? ulink.udimI ?? 'Unknown'}',
                    'Active: ${_yesNo(ulink.uia)}',
                    'Flashed: ${_yesNo(ulink.uif)}',
                    if (ulink.umd != null) 'Maximum devices: ${ulink.umd}',
                    if (ulink.dCount != null) 'Devices: ${ulink.dCount}',
                  ].join('\n'),
                ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      ),
    ),
  );
}

class _CompanyInventoryChip extends StatelessWidget {
  const _CompanyInventoryChip({
    required this.label,
    required this.icon,
    this.color,
  });

  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: resolved.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: resolved.withValues(alpha: .4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: resolved),
            const SizedBox(width: 4),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _CompanyUlinksEmpty extends StatelessWidget {
  const _CompanyUlinksEmpty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.hub_outlined, size: 36),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _CompanyUlinksRetry extends StatelessWidget {
  const _CompanyUlinksRetry({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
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
        Text(error, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_outlined),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}

class ApiDevicesScreen extends StatefulWidget {
  const ApiDevicesScreen({
    super.key,
    required this.company,
    required this.ulink,
    required this.session,
    required this.repository,
    this.loginPreferences,
  });
  final ApiCompany company;
  final ApiUlink ulink;
  final ApiSession session;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  @override
  State<ApiDevicesScreen> createState() => _ApiDevicesScreenState();
}

class _ApiDevicesScreenState extends State<ApiDevicesScreen> {
  late Future<List<ApiDevice>> _devices = _load();
  Future<List<ApiDevice>> _load() => widget.repository.getDevices(
    userId: widget.session.userId,
    companyId: widget.company.cid,
    ulinkId: widget.ulink.uid,
  );

  /*
   * The former route-local unflash orchestration is retained here as history
   * while the route now invokes UlinkUnflashAction, the shared presentation
   * entry point used by both dashboard locations.
   *
  UlinkUnflashStage? _unflashStage;
  String? _unflashError;
  UlinkRepositoryUnflashApiGateway? _pendingUnflashApi;
  UlinkUnflashSelection? _pendingUnflashSelection;
  Future<List<ApiDevice>> _load() => widget.repository.getDevices(
    userId: widget.session.userId,
    companyId: widget.company.cid,
    ulinkId: widget.ulink.uid,
  );

  Future<void> _unflashSelectedUlink() async {
    if (widget.ulink.uif != true || _unflashStage != null) return;
    final password = await _askForPassword(
      context,
      title: 'Confirm API password',
      actionLabel: 'Sign in and continue',
    );
    if (password == null || !mounted) return;
    try {
      final username =
          await (widget.loginPreferences ??
                  SharedPreferencesUlinkLoginPreferences())
              .readUsername() ??
          widget.session.userName;
      final api = UlinkRepositoryUnflashApiGateway(widget.repository);
      final freshLogin = await api.authenticateFreshly(
        username: username,
        password: password,
      );
      if (!mounted) return;
      await _runUnflashFlow(freshLogin, api);
    } on UlinkApiException catch (error) {
      if (mounted) setState(() => _unflashError = error.message);
    }
  }

  Future<void> _runUnflashFlow(
    ApiLoginResult freshLogin,
    UlinkRepositoryUnflashApiGateway api,
  ) async {
    if (widget.ulink.uif != true || _unflashStage != null) return;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Unflash U-Link?'),
            content: Text(
              'Company: ${widget.company.cName}\n'
              'U-Link UCode: ${widget.ulink.uCode}\n'
              'U-Link UID: ${widget.ulink.uid}\n\n'
              'This permanently clears the UCode from the physical U-Link and returns its Bluetooth name to ULINK.\n\n'
              'The server operation may delete linked device data.\n\n'
              'Wi-Fi, password, APN, mode, calibration, and unrelated settings are not erased.\n\n'
              'Unflashing removes this U-Link’s identity and resets associated server device data. This cannot be undone automatically.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Permanently unflash U-Link'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _unflashError = null;
      _unflashStage = null;
    });
    try {
      final selection = UlinkUnflashSelection(
        session: freshLogin.session,
        company: widget.company,
        ulink: widget.ulink,
      );
      _pendingUnflashApi = api;
      _pendingUnflashSelection = selection;
      await UlinkUnflashWorkflow(
        ble: FlutterUlinkUnflashBleGateway(),
        api: api,
      ).run(
        selection,
        onProgress: (stage) {
          if (mounted) setState(() => _unflashStage = stage);
        },
      );
      if (!mounted) return;
      final next = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('U-Link unflashed successfully'),
          content: const Text(
            'The U-Link is now factory-advertising as ULINK and its server assignment has been cleared.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'dashboard'),
              child: const Text('Return to dashboard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'flash'),
              child: const Text('Flash a new U-Code'),
            ),
          ],
        ),
      );
      if (mounted && next != null) {
        // Both choices return through the company flow with a refresh signal;
        // the dashboard exposes the existing Flash New U-Link control.
        Navigator.of(context).pop(true);
      }
    } on UlinkUnflashException catch (error) {
      if (mounted) {
        setState(() {
          _unflashError = error.message;
          if (!error.pendingServerRetry) {
            _pendingUnflashApi = null;
            _pendingUnflashSelection = null;
          }
        });
      }
    } on UlinkApiException catch (error) {
      if (mounted) setState(() => _unflashError = error.message);
    } finally {
      if (mounted && _unflashStage != UlinkUnflashStage.completed) {
        setState(() => _unflashStage = null);
      }
    }
  }

  Future<void> _retryPendingUnflashServerUpdate() async {
    final api = _pendingUnflashApi;
    final selection = _pendingUnflashSelection;
    if (api == null || selection == null || _unflashStage != null) return;
    setState(() {
      _unflashError = null;
      _unflashStage = UlinkUnflashStage.updatingServer;
    });
    try {
      final ulinks = await api.retryPendingUpdate(selection);
      if (ulinks.any(
        (item) => item.uid == selection.ulink.uid && item.uif == true,
      )) {
        throw const UlinkUnflashException(
          'The server still shows this U-Link as flashed. Needs reconciliation; do not reflash it.',
          needsReconciliation: true,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('U-Link unflashed successfully')),
      );
      Navigator.of(context).pop(true);
    } on UlinkUnflashException catch (error) {
      if (mounted) setState(() => _unflashError = error.message);
    } on UlinkApiException catch (error) {
      if (mounted) setState(() => _unflashError = error.message);
    } finally {
      if (mounted) setState(() => _unflashStage = null);
    }
  }

  */
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.ulink.uCode),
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
    body: FutureBuilder<List<ApiDevice>>(
      future: _devices,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _DevicesScreenFrame(
            company: widget.company,
            ulink: widget.ulink,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: _DeviceStaticSurface(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return _DevicesScreenFrame(
            company: widget.company,
            ulink: widget.ulink,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: _DeviceRetrySurface(
                  error: _friendly(snapshot.error),
                  onRetry: () => setState(() => _devices = _load()),
                ),
              ),
            ),
          );
        }
        final devices = snapshot.data ?? const <ApiDevice>[];
        return _DevicesScreenFrame(
          company: widget.company,
          ulink: widget.ulink,
          deviceCount: devices.length,
          child: RefreshIndicator(
            onRefresh: () async => setState(() => _devices = _load()),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: devices.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.ulink.uif == true)
                        _DeviceDestructiveSection(
                          child: UlinkUnflashAction(
                            company: widget.company,
                            ulink: widget.ulink,
                            session: widget.session,
                            repository: widget.repository,
                            loginPreferences: widget.loginPreferences,
                            filled: true,
                            onCompleted: (_) => Navigator.of(context).pop(true),
                          ),
                        ),
                      if (devices.isEmpty) ...[
                        const SizedBox(height: 16),
                        const _DeviceStaticSurface(
                          child: _DeviceEmptySurface(
                            'No devices are assigned to this U-Link.',
                          ),
                        ),
                      ],
                    ],
                  );
                }
                final device = devices[index - 1];
                return _DeviceInventoryRow(device: device);
              },
            ),
          ),
        );
      },
    ),
  );
}

class _DevicesScreenFrame extends StatelessWidget {
  const _DevicesScreenFrame({
    required this.company,
    required this.ulink,
    required this.child,
    this.deviceCount,
  });

  final ApiCompany company;
  final ApiUlink ulink;
  final Widget child;
  final int? deviceCount;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: _DeviceStaticSurface(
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
                  child: const Icon(Icons.memory_outlined, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Selected U-Link',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ulink.uCode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontFamily: 'monospace',
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        deviceCount == null
                            ? company.cName
                            : '${company.cName} • $deviceCount devices',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                _DeviceStatusChip(
                  label: ulink.uif == true ? 'Flashed' : 'Not flashed',
                  icon: ulink.uif == true
                      ? Icons.bolt_outlined
                      : Icons.pending_outlined,
                  color: ulink.uif == true
                      ? const Color(0xFF2E9E6F)
                      : Theme.of(context).colorScheme.tertiary,
                ),
              ],
            ),
          ),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

class _DeviceStaticSurface extends StatelessWidget {
  const _DeviceStaticSurface({required this.child});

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

class _DeviceDestructiveSection extends StatelessWidget {
  const _DeviceDestructiveSection({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: error.withValues(alpha: .5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_outlined, color: error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Destructive action',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Unflash this U-Link only when its device assignment should be cleared.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _DeviceInventoryRow extends StatelessWidget {
  const _DeviceInventoryRow({required this.device});

  final ApiDevice device;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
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
          device.dCode,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontFamily: 'monospace',
            letterSpacing: 1.15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(device.dCode),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (device.deviceName != null) Text(device.deviceName!),
            if (device.deviceType != null) ...[
              if (device.deviceName != null) const SizedBox(height: 2),
              Text(device.deviceType!),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _DeviceStatusChip(
                  label: 'Assigned',
                  icon: Icons.link_outlined,
                ),
                _DeviceStatusChip(
                  label: 'Flashed: ${_yesNo(device.dif)}',
                  icon: device.dif == true
                      ? Icons.bolt_outlined
                      : Icons.pending_outlined,
                  color: device.dif == true
                      ? const Color(0xFF2E9E6F)
                      : Theme.of(context).colorScheme.tertiary,
                ),
                _DeviceStatusChip(
                  label: 'Active: ${_yesNo(device.dia)}',
                  icon: device.dia == true
                      ? Icons.check_circle_outline
                      : Icons.pause_circle_outline,
                  color: device.dia == true
                      ? const Color(0xFF2E9E6F)
                      : Theme.of(context).colorScheme.tertiary,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _DeviceStatusChip extends StatelessWidget {
  const _DeviceStatusChip({
    required this.label,
    required this.icon,
    this.color,
  });

  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: resolved.withValues(alpha: .4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: resolved),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _DeviceEmptySurface extends StatelessWidget {
  const _DeviceEmptySurface(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.devices_other_outlined, size: 36),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _DeviceRetrySurface extends StatelessWidget {
  const _DeviceRetrySurface({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _DeviceStaticSurface(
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
          Text(error, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_outlined),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

class ApiCompanyAdminDashboardScreen extends StatelessWidget {
  const ApiCompanyAdminDashboardScreen({
    super.key,
    required this.login,
    required this.repository,
    this.loginPreferences,
  });
  final ApiLoginResult login;
  final UlinkApiRepository repository;
  final UlinkLoginPreferences? loginPreferences;
  @override
  Widget build(BuildContext context) {
    final activeUlinks = login.ulinks.where((ulink) => ulink.uia == true).length;
    final flashedUlinks = login.ulinks.where((ulink) => ulink.uif == true).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Company Admin dashboard'),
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
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              style: IconButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.error.withValues(alpha: .1),
                minimumSize: const Size(48, 48),
              ),
              onPressed: () async {
                await repository.logout();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute<void>(
                      builder: (_) => const UlinkLoginScreen(),
                    ),
                    (route) => route.isFirst,
                  );
                }
              },
              icon: const Icon(Icons.logout_outlined),
              tooltip: 'Log out',
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _CompanyAdminSummaryHero(login: login),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _CompanyAdminMetricTile(
                  label: 'U-Links',
                  value: '${login.ulinks.length}',
                  icon: Icons.hub_outlined,
                  colors: const [Color(0xFFFF7AA8), Color(0xFFAE5BD9)],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompanyAdminMetricTile(
                  label: 'Active',
                  value: '$activeUlinks',
                  icon: Icons.check_circle_outline,
                  colors: const [Color(0xFF4CA978), Color(0xFF398B74)],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompanyAdminMetricTile(
                  label: 'Flashed',
                  value: '$flashedUlinks',
                  icon: Icons.bolt_outlined,
                  colors: const [Color(0xFF8D60E2), Color(0xFF5E5BD0)],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('U-Links', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (login.ulinks.isEmpty)
            const _CompanyAdminStaticSurface(
              child: _CompanyAdminEmptySurface(
                'No U-Links were returned for this account.',
              ),
            ),
          ...login.ulinks.map(
            (ulink) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CompanyAdminUlinkRow(ulink: ulink),
            ),
          ),
          const SizedBox(height: 8),
          const _CompanyAdminStaticSurface(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Portfolio access notes'),
                  SizedBox(height: 8),
                  Text(
                    'Device provisioning is restricted to an authorized CompanyID. The current API Login response does not provide CompanyID, so GetDevices and device provisioning remain disabled.',
                  ),
                  SizedBox(height: 8),
                  Text(
                    'U-Link reset is disabled until the destructive confirmation and fresh-password flow is completed.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanyAdminStaticSurface extends StatelessWidget {
  const _CompanyAdminStaticSurface({required this.child});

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

class _CompanyAdminSummaryHero extends StatelessWidget {
  const _CompanyAdminSummaryHero({required this.login});

  final ApiLoginResult login;

  @override
  Widget build(BuildContext context) => _CompanyAdminStaticSurface(
    child: Padding(
      padding: const EdgeInsets.all(16),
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
            child: const Icon(Icons.admin_panel_settings_outlined, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company administrator',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  login.session.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Portfolio overview',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.shield_outlined),
        ],
      ),
    ),
  );
}

class _CompanyAdminMetricTile extends StatelessWidget {
  const _CompanyAdminMetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.colors,
  });

  final String label;
  final String value;
  final IconData icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 96),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.white),
        const Spacer(),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: Colors.white),
        ),
      ],
    ),
  );
}

class _CompanyAdminUlinkRow extends StatelessWidget {
  const _CompanyAdminUlinkRow({required this.ulink});

  final ApiUlink ulink;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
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
          ulink.uCode,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontFamily: 'monospace',
            letterSpacing: 1.15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(ulink.uCode),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _CompanyAdminStatusChip(
                  label: _activeLabel(ulink.uia),
                  icon: ulink.uia == true
                      ? Icons.check_circle_outline
                      : Icons.pause_circle_outline,
                  color: ulink.uia == true
                      ? const Color(0xFF2E9E6F)
                      : Theme.of(context).colorScheme.tertiary,
                ),
                _CompanyAdminStatusChip(
                  label: ulink.uif == true ? 'Flashed' : 'Not flashed',
                  icon: ulink.uif == true
                      ? Icons.bolt_outlined
                      : Icons.pending_outlined,
                  color: ulink.uif == true
                      ? const Color(0xFF2E9E6F)
                      : Theme.of(context).colorScheme.tertiary,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                'Integration mode: ${ulink.udimC ?? ulink.udimI ?? 'Unknown'}',
                'Active: ${_yesNo(ulink.uia)}',
                'Flashed: ${_yesNo(ulink.uif)}',
                if (ulink.umd != null) 'Maximum devices: ${ulink.umd}',
                if (ulink.dCount != null) 'Devices: ${ulink.dCount}',
              ].join('\n'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CompanyAdminStatusChip extends StatelessWidget {
  const _CompanyAdminStatusChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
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

class _CompanyAdminEmptySurface extends StatelessWidget {
  const _CompanyAdminEmptySurface(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.hub_outlined, size: 36),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text(text, textAlign: TextAlign.center),
  );
}

String _yesNo(bool? value) => value == null
    ? 'Unknown'
    : value
    ? 'Yes'
    : 'No';
String _activeLabel(bool? value) => value == null
    ? 'Active unknown'
    : value
    ? 'Active'
    : 'Inactive';
String _friendly(Object? error) {
  if (error is! UlinkApiException) {
    return 'The service is unavailable. Please check your connection and try again.';
  }
  return switch (error.statusCode) {
    401 => 'Your API session has expired. Sign in again.',
    403 => 'You do not have permission to view this data.',
    404 => 'The requested U-Link data was not found.',
    429 => 'Too many requests. Please wait and try again.',
    503 => 'The API service is temporarily unavailable.',
    _ => error.message,
  };
}

// ignore: unused_element
class _UnflashStatusPanel extends StatelessWidget {
  const _UnflashStatusPanel({
    this.stage,
    this.error,
    this.onRetryPendingServerUpdate,
  });
  final UlinkUnflashStage? stage;
  final String? error;
  final VoidCallback? onRetryPendingServerUpdate;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unflash status',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (stage != null) ...[const SizedBox(height: 8), Text(stage!.label)],
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (onRetryPendingServerUpdate != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetryPendingServerUpdate,
              child: const Text('Retry pending server update'),
            ),
          ],
        ],
      ),
    ),
  );
}

Future<String?> _askForPassword(
  BuildContext context, {
  String title = 'Refresh session data',
  String actionLabel = 'Refresh',
}) async {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => Theme(
      data: _dashboardTheme(context),
      child: AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(actionLabel),
          ),
        ],
      ),
    ),
  );
}

ThemeData _dashboardTheme(BuildContext context) {
  final systemBrightness = MediaQuery.platformBrightnessOf(context);
  final controller = Provider.of<ThemeController?>(context, listen: false);
  return UlinkAppTheme.forBrightness(
    controller?.effectiveBrightness(systemBrightness) ?? systemBrightness,
  );
}
