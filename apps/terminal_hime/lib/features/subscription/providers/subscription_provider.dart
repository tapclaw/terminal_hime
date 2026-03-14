import 'dart:io' show Platform;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/subscription_state.dart';

part 'subscription_provider.g.dart';

/// RevenueCat API keys — replace with real keys from RevenueCat dashboard.
const _iosApiKey = 'appl_REPLACE_WITH_IOS_KEY';
const _androidApiKey = 'goog_REPLACE_WITH_ANDROID_KEY';

/// The entitlement identifier configured in RevenueCat dashboard.
const _entitlementId = 'premium';

@Riverpod(keepAlive: true)
class SubscriptionNotifier extends _$SubscriptionNotifier {
  @override
  SubscriptionState build() {
    Future.microtask(_initialize);
    return const SubscriptionState(isLoading: true);
  }

  Future<void> _initialize() async {
    try {
      final apiKey = Platform.isIOS ? _iosApiKey : _androidApiKey;
      await Purchases.configure(PurchasesConfiguration(apiKey));

      Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdate);
      ref.onDispose(() {
        Purchases.removeCustomerInfoUpdateListener(_onCustomerInfoUpdate);
      });

      final customerInfo = await Purchases.getCustomerInfo();
      _updateFromCustomerInfo(customerInfo);
    } catch (e) {
      state = SubscriptionState(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  void _onCustomerInfoUpdate(CustomerInfo info) {
    _updateFromCustomerInfo(info);
  }

  void _updateFromCustomerInfo(CustomerInfo info) {
    final entitlement = info.entitlements.all[_entitlementId];
    final isActive = entitlement?.isActive ?? false;

    state = SubscriptionState(
      isLoading: false,
      isActive: isActive,
      expiresAt: entitlement?.expirationDate != null
          ? DateTime.tryParse(entitlement!.expirationDate!)
          : null,
      activeProductId: entitlement?.productIdentifier,
    );
  }

  Future<bool> checkTrialAvailable() async {
    try {
      final offerings = await Purchases.getOfferings();
      final packages = offerings.current?.availablePackages ?? [];
      return packages.any(
        (p) => p.storeProduct.introductoryPrice != null,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> purchase(Package package) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _updateFromCustomerInfo(result.customerInfo);
    } on PlatformException catch (e) {
      final errorCode = PurchasesErrorHelper.getErrorCode(e);
      if (errorCode == PurchasesErrorCode.purchaseCancelledError) {
        state = state.copyWith(isLoading: false);
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e.toString(),
        );
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> restore() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final info = await Purchases.restorePurchases();
      _updateFromCustomerInfo(info);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Restore failed: $e',
      );
    }
  }
}

/// Convenience provider — watch this to check premium status.
@riverpod
bool isPremium(Ref ref) {
  return ref.watch(subscriptionNotifierProvider).isActive;
}
