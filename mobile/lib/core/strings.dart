/// User-facing text. English only for the MVP; add languages by adding maps keyed by the same keys
/// once translations are reviewed (language decision is a Phase-0 exit criterion).
class S {
  static const appName = 'CropCare AI';

  static const disclaimer = 'Advisory only, not a laboratory diagnosis. Confirm with an agronomist or '
      'extension officer before acting.';

  static const advisory = <String, String>{
    'no_data': 'Scan a leaf and add your farm to get weather-based disease risk.',
    'risk_low_no_scan': 'Weather risk is low for the coming days. Keep up routine field checks.',
    'risk_moderate_no_scan': 'Weather is moderately favourable for disease. Check plants more often and scan '
        'any suspicious leaves.',
    'risk_high_no_scan': 'Weather is highly favourable for disease. Inspect plants soon and scan any suspicious leaves.',
    'healthy_risk_unknown': 'The scanned leaf looks healthy. Weather risk is currently unavailable.',
    'healthy_low_risk': 'The scanned leaf looks healthy and weather risk is low.',
    'healthy_moderate_risk': 'The leaf looks healthy, but weather is moderately favourable for disease. '
        'Re-check in 2-3 days.',
    'healthy_high_risk': 'The leaf looks healthy, but weather is highly favourable for disease. Inspect closely '
        'and re-scan in 2-3 days.',
    'disease_risk_unknown': 'Possible disease detected. Weather risk is unavailable. Confirm with an expert.',
    'disease_low_risk': 'Possible disease detected. Weather risk is low, but please confirm with an expert.',
    'disease_moderate_risk': 'Possible disease detected and weather is moderately favourable for spread. '
        'Confirm with an expert soon.',
    'disease_high_risk': 'Possible disease detected and weather is highly favourable for spread. '
        'Seek expert confirmation promptly.',
    'uncertain_retake': 'The result is uncertain, so no diagnosis is shown. Retake the photo using the tips.',
    'uncertain_moderate_risk': 'The result is uncertain and weather risk is moderate. Retake the photo and '
        'inspect plants more often.',
    'uncertain_high_risk': 'The result is uncertain and weather risk is high. Retake the photo and consider '
        'asking an expert.',
  };

  static const actions = <String, String>{
    'scan_a_leaf': 'Scan a leaf',
    'check_weather_updates': 'Check weather updates when online',
    'continue_routine_monitoring': 'Continue routine monitoring',
    'scout_field_more_often': 'Scout the field more often',
    'consult_extension_officer': 'Consult an extension officer or agronomist',
    'rescan_in_2_3_days': 'Re-scan in 2-3 days',
    'follow_local_guidance': 'Follow locally approved guidance',
    'retake_photo': 'Retake the photo (one leaf, good light, in focus)',
  };

  static const abstainReasons = <String, String>{
    'low_confidence': 'The model is not confident enough to name a condition.',
    'poor_image_quality': 'The photo quality is too low for a reliable result.',
    'no_leaf_detected': 'No tomato leaf could be found clearly in the photo.',
    'not_a_tomato_leaf': 'This does not look like a tomato leaf. Please retake the photo with a single tomato leaf centered.',
  };

  static const qualityFlags = <String, String>{
    'too_dark': 'Too dark - move to better light',
    'too_bright': 'Too bright - avoid direct glare',
    'blurry': 'Blurry - hold steady and tap to focus',
    'low_resolution': 'Low resolution - move closer',
    'low_leaf_coverage': 'Leaf fills little of the frame - move closer',
    'no_leaf_detected': 'No leaf detected',
  };

  static const framingTips = [
    'Photograph one leaf at a time, filling most of the frame.',
    'Use daylight; avoid harsh shadows and glare.',
    'Hold steady and tap the screen to focus.',
    'Show the affected side of the leaf.',
  ];

  static const diseaseNames = <String, String>{
    'tomato_late_blight': 'Late blight',
    'tomato_early_blight': 'Early blight',
  };

  static String riskLevel(String level) => switch (level) {
        'low' => 'Low risk',
        'moderate' => 'Moderate risk',
        'high' => 'High risk',
        _ => 'Risk unavailable',
      };

  static String alertMessage(String key, Map<String, dynamic> params) {
    final disease = diseaseNames[params['disease_code']] ?? 'disease';
    final days = params['horizon_days'] ?? '?';
    return switch (key) {
      'risk_high' => 'High $disease risk expected in the next $days days',
      'risk_moderate' => 'Moderate $disease risk expected in the next $days days',
      _ => key,
    };
  }
}
