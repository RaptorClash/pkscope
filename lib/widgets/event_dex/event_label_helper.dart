import '../../i18n/strings.g.dart';

/// Shared human-readable localized label helpers for Event Dex enums.
class EventLabelHelper {
  static String regionLabel(String code) => switch (code) {
    'GLOBAL' => t.event_region_global,
    'EU' => t.event_region_eu,
    'NA' => t.event_region_na,
    'JP' => t.event_region_jp,
    'KR' => t.event_region_kr,
    'TW_HK' => t.event_region_tw_hk,
    'IN_LIFE' => t.event_region_in_life,
    _ => code,
  };

  static String categoryLabel(String code) {
    if (code == 'HOME') return t.event_cat_home;
    if (code == 'SPINOFF') return t.event_cat_spinoff;
    if (code.startsWith('MAIN_GEN')) {
      return 'Gen ${code.substring('MAIN_GEN'.length)}';
    }
    return code;
  }

  static String typeLabel(String code) => switch (code) {
    'WIFI' => t.event_type_wifi,
    'SERIAL_CODE' => t.event_type_serial_code,
    'LOCAL_IN_LIFE' => t.event_type_local_in_life,
    'QR_CODE' => t.event_type_qr_code,
    'HOME_GIFT' => t.event_type_home_gift,
    'SPINOFF_TRANSFER' => t.event_type_spinoff_transfer,
    _ => code,
  };

  static String lifecycleLabel(String status) => switch (status) {
    'active' => t.event_status_active,
    'upcoming' => t.event_status_upcoming,
    'permanent' => t.event_status_permanent,
    _ => t.event_status_expired,
  };

  static String shinyLabel(String shinyType) => switch (shinyType) {
    'guaranteed_shiny' => t.event_shiny_guaranteed,
    'shiny_possible' => t.event_shiny_possible,
    _ => t.event_shiny_locked,
  };

  /// Generic label resolver for multi-select dialogs.
  static String resolve(String group, String code) => switch (group) {
    'region' => regionLabel(code),
    'category' => categoryLabel(code),
    'type' => typeLabel(code),
    'lifecycle' => lifecycleLabel(code),
    'shiny' => shinyLabel(code),
    _ => code,
  };
}
