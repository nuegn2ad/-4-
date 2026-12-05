import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../data/rental_store.dart';
import '../models/rental_item.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../widgets/confirm_dialog.dart';
import 'admin_my_page.dart';
import 'admin_page.dart';
import 'admin_requests_page.dart';
import 'admin_returns_page.dart';
import 'item_detail_page.dart';
import 'item_list_page.dart';
import 'login_page.dart';
import 'my_page.dart';
import 'my_rentals_page.dart';
import 'notifications_page.dart';

class _TabInfo {
  const _TabInfo({
    required this.title,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
    this.badge = 0,
  });

  final String title;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
  final int badge;
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.userId,
    required this.isAdmin,
  });

  /// 학생이면 학번, 관리자면 관리자 이름
  final String userId;
  final bool isAdmin;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;

  Future<void> _logout() async {
    final ok = await showConfirmDialog(
      context,
      title: '로그아웃',
      message: '정말 로그아웃 하시겠습니까?',
      confirmText: '로그아웃',
      cancelText: '취소',
    );
    if (!ok || !mounted) return;

    await authService.signOut();
    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  void _openDetail(RentalItem item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailPage(
          item: item,
          userId: widget.userId,
          canReserve: !widget.isAdmin,
          onViewRentals: () => setState(() => selectedIndex = 1),
        ),
      ),
    );
  }

  List<_TabInfo> _studentTabs() {
    return [
      _TabInfo(
        title: '물품 목록',
        label: '물품 목록',
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2,
        page: ItemListPage(items: rentalStore.items, onSelect: _openDetail),
      ),
      _TabInfo(
        title: '내 대여 내역',
        label: '내 대여 내역',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment,
        page: MyRentalsPage(studentId: widget.userId),
      ),
      _TabInfo(
        title: '알림',
        label: '알림',
        icon: Icons.notifications_outlined,
        selectedIcon: Icons.notifications,
        page: NotificationsPage(userId: widget.userId),
        badge: rentalStore.unreadCount(widget.userId),
      ),
      _TabInfo(
        title: '마이페이지',
        label: '마이',
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        page: MyPage(
          userId: widget.userId,
          onLogout: _logout,
          onViewRentals: () => setState(() => selectedIndex = 1),
          onViewNotifications: () => setState(() => selectedIndex = 2),
        ),
      ),
    ];
  }

  List<_TabInfo> _adminTabs() {
    final pending =
        rentalStore.countWhere((r) => r.stage == RentalStage.pending);
    final overdue =
        rentalStore.countWhere((r) => r.status == RentalStatus.overdue);

    // 주의: 아래 관리자 페이지들은 const로 만들면 데이터가 바뀌어도
    // 화면이 다시 그려지지 않으므로 const를 붙이지 않습니다.
    return [
      _TabInfo(
        title: '물품 목록',
        label: '목록',
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2,
        page: ItemListPage(items: rentalStore.items, onSelect: _openDetail),
      ),
      _TabInfo(
        title: '예약 승인',
        label: '승인',
        icon: Icons.how_to_reg_outlined,
        selectedIcon: Icons.how_to_reg,
        page: AdminRequestsPage(),
        badge: pending,
      ),
      _TabInfo(
        title: '반납 관리',
        label: '반납',
        icon: Icons.assignment_return_outlined,
        selectedIcon: Icons.assignment_return,
        page: AdminReturnsPage(),
        badge: overdue,
      ),
      _TabInfo(
        title: '물품 관리',
        label: '물품 관리',
        icon: Icons.build_outlined,
        selectedIcon: Icons.build,
        page: AdminPage(),
      ),
      _TabInfo(
        title: '관리자 마이페이지',
        label: '마이',
        icon: Icons.admin_panel_settings_outlined,
        selectedIcon: Icons.admin_panel_settings,
        page: AdminMyPage(userId: widget.userId, onLogout: _logout),
        badge: rentalStore.unreadCount(widget.userId),
      ),
    ];
  }

  Widget _tabIcon(IconData icon, int badge) {
    if (badge <= 0) return Icon(icon);
    return Badge.count(count: badge, child: Icon(icon));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rentalStore,
      builder: (context, _) {
        final tabs = widget.isAdmin ? _adminTabs() : _studentTabs();
        if (selectedIndex >= tabs.length) selectedIndex = 0;
        final current = tabs[selectedIndex];

        Widget body = current.page;
        if (rentalStore.loading) {
          body = const Center(child: CircularProgressIndicator());
        } else if (rentalStore.syncError != null) {
          body = Column(
            children: [
              Container(
                width: double.infinity,
                color: AppColors.dangerSoft,
                padding: const EdgeInsets.all(12),
                child: Text(
                  rentalStore.syncError!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 13,
                  ),
                ),
              ),
              Expanded(child: current.page),
            ],
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(current.title),
            backgroundColor: AppColors.background,
            actions: [
              Center(
                child: Text(
                  widget.isAdmin
                      ? '관리자'
                      : '${rentalStore.nameOf(widget.userId)} ${widget.userId}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              IconButton(
                tooltip: '로그아웃',
                icon: const Icon(Icons.logout),
                onPressed: _logout,
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) {
              setState(() => selectedIndex = index);
            },
            destinations: [
              for (final t in tabs)
                NavigationDestination(
                  icon: _tabIcon(t.icon, t.badge),
                  selectedIcon: _tabIcon(t.selectedIcon, t.badge),
                  label: t.label,
                ),
            ],
          ),
        );
      },
    );
  }
}