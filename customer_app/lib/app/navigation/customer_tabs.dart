import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Original frontend tab order and icons. Add a branch only after its feature
/// is migrated and verified; a null branch never changes navigation state.
class CustomerTab {
  const CustomerTab(
    this.id,
    this.label,
    this.icon,
    this.path, {
    this.branchIndex,
  });
  final String id;
  final String label;
  final IconData icon;
  final String path;
  final int? branchIndex;
}

const customerTabs = [
  CustomerTab('home', 'Home', LucideIcons.home, '/home', branchIndex: 0),
  CustomerTab(
    'categories',
    'Categories',
    LucideIcons.layoutGrid,
    '/categories',
    branchIndex: 1,
  ),
  CustomerTab(
    'ai',
    'Stylist AI',
    LucideIcons.sparkles,
    '/stylist',
    branchIndex: 2,
  ),
  CustomerTab(
    'orders',
    'Orders',
    LucideIcons.shoppingBag,
    '/orders',
    branchIndex: 3,
  ),
  CustomerTab(
    'account',
    'Account',
    LucideIcons.user,
    '/account',
    branchIndex: 4,
  ),
];
