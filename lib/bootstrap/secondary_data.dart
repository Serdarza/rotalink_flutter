import 'dart:async';

import '../data/campaign_repository.dart';
import '../data/facility_address_repository.dart';
import '../data/facility_follow_store.dart';
import '../data/facility_price_repository.dart';
import '../data/facility_reservation_repository.dart';
import '../data/gezi_yemek_repository.dart';
import '../data/guide_engagement_store.dart';
import '../data/guide_repository.dart';
import '../data/hediyelik_repository.dart';
import '../data/kamp_repository.dart';
import '../data/sosyal_menu_repository.dart';
import '../services/facility_follow_notifier.dart';

/// Fiyat, adres, gezi, kampanya ve rehber verisi; ana ekranı bekletmeden yüklenir.
Future<void> warmSecondaryData() async {
  await Future.wait<void>([
    CampaignRepository.instance.ensureLocalDataReady(),
    FacilityPriceRepository.instance.ensureLocalDataReady(),
    FacilityAddressRepository.instance.ensureLocalDataReady(),
    FacilityReservationRepository.instance.ensureLocalDataReady(),
    FacilityFollowStore.instance.ensureLoaded(),
    GeziYemekRepository.instance.ensureLocalDataReady(),
    SosyalMenuRepository.instance.ensureLocalDataReady(),
    GuideRepository.instance.ensureLocalDataReady(),
    GuideEngagementStore.instance.ensureLoaded(),
    KampRepository.instance.ensureLoaded(),
    HediyelikRepository.instance.ensureLoaded(),
  ]);
  FacilityFollowNotifier.instance.start();
  unawaited(FacilityFollowNotifier.instance.checkNow());
}
