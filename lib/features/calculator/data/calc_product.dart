/// Every calculator the app offers, with its API routes.
///
/// The routes live under `/api/v1/calculator/` on the Django backend. All but
/// private car and Yuva are the web's own calculate/save views behind JWT
/// (`apps/calculator/api/views_web_bridge.py`), so each answers exactly as the
/// website does:
///
///   POST price  {payload} -> 200 {status: ok, result{...}}
///                          | 400 {status: error, message}
///   POST save   {payload + proposer_name, mobile, email, add_to_crm,
///                save_token, ...product extras}
///             -> 200 {status: ok, quote_id, total_premium, message,
///                     added_to_crm (always false), already_saved?}
///              | 400 {status: error, message}
///
/// The server keeps no customer name and no CRM: `add_to_crm` is acted on
/// by the app, which puts the customer into the CRM on the phone.
///
/// A save with the same `save_token` as an earlier one returns that quote
/// instead of a second one (not private car: its API save ignores the token).
library;

enum CalcGroup { vehicle, health }

enum CalcProduct {
  privateCar(
    label: 'Private Car',
    subtitle: 'Sedans, SUVs and hatchbacks',
    group: CalcGroup.vehicle,
    pricePath: '/calculator/private-car/',
    savePath: '/calculator/private-car/save/',
  ),
  twoWheeler(
    label: 'Two Wheeler',
    subtitle: 'Bikes and scooters',
    group: CalcGroup.vehicle,
    pricePath: '/calculator/two-wheeler/',
    savePath: '/calculator/two-wheeler/save/',
  ),
  commercial(
    label: 'Commercial',
    subtitle: 'Goods and passenger vehicles',
    group: CalcGroup.vehicle,
    pricePath: '/calculator/commercial/',
    savePath: '/calculator/commercial/save/',
  ),
  misc(
    label: 'Misc Vehicles',
    subtitle: 'Specialty vehicles and equipment',
    group: CalcGroup.vehicle,
    pricePath: '/calculator/misc/',
    savePath: '/calculator/misc/save/',
  ),
  yuva(
    label: 'Yuva Bharat',
    subtitle: 'Health cover for younger individuals',
    group: CalcGroup.health,
    pricePath: '/calculator/yuva-bharat/',
    savePath: '/calculator/yuva-bharat/save/',
  ),
  mediclaim(
    label: 'Mediclaim',
    subtitle: 'Individual health protection',
    group: CalcGroup.health,
    pricePath: '/calculator/mediclaim/',
    savePath: '/calculator/mediclaim/save/',
  ),
  nbFloater(
    label: 'Floater Mediclaim',
    subtitle: 'New India Floater Mediclaim: family protection',
    group: CalcGroup.health,
    pricePath: '/calculator/nb-floater/',
    savePath: '/calculator/nb-floater/save/',
  ),
  ashakiran(
    label: 'Asha Kiran',
    subtitle: 'Health cover for the family',
    group: CalcGroup.health,
    pricePath: '/calculator/ashakiran/',
    savePath: '/calculator/ashakiran/save/',
  ),
  sanjeevani(
    label: 'Arogya Sanjeevani',
    subtitle: 'Arogya Sanjeevani Policy',
    group: CalcGroup.health,
    pricePath: '/calculator/sanjeevani/',
    savePath: '/calculator/sanjeevani/save/',
  ),
  cancerGuard(
    label: 'Cancer Guard',
    subtitle: 'Cancer protection',
    group: CalcGroup.health,
    pricePath: '/calculator/cancer-guard/',
    savePath: '/calculator/cancer-guard/save/',
  );

  const CalcProduct({
    required this.label,
    required this.subtitle,
    required this.group,
    required this.pricePath,
    required this.savePath,
  });

  final String label;
  final String subtitle;
  final CalcGroup group;

  /// Relative to `AppConfig.apiRoot`, like every other path.
  final String pricePath;
  final String savePath;
}
