/// Public emergency numbers for a few places, for reading offline.
///
/// Every number below was checked on 2026-12-28 against at least two public
/// sources: Wikipedia's "List of emergency telephone numbers" and an official
/// or government page (European Commission for 112, gov.uk, FCC and 911.gov,
/// triplezero.gov.au, police.govt.nz, India's Ministry of Home Affairs ERSS
/// page, JNTO for Japan, SCDF for Singapore, and the Western Cape government
/// and the US Embassy for South Africa). Numbers change, so the screen tells the user to
/// verify locally. An entry is left out rather than guessed.
const emergencyNumbersSource =
    'Wikipedia "List of emergency telephone numbers", checked against official government pages';

/// The date the list was last checked.
const emergencyNumbersChecked = '28 Dec 2026';

class EmergencyNumberEntry {
  const EmergencyNumberEntry({
    required this.country,
    required this.regions,
    this.general,
    this.police,
    this.ambulance,
    this.fire,
    this.note = '',
  });

  final String country;

  /// ISO 3166-1 alpha-2 codes the entry covers.
  final List<String> regions;
  final String? general;
  final String? police;
  final String? ambulance;
  final String? fire;
  final String note;

  /// Every number on this entry, without repeats.
  List<String> get allNumbers => {
        for (final n in [general, police, ambulance, fire]) ?n,
      }.toList();
}

const emergencyNumbers = <EmergencyNumberEntry>[
  EmergencyNumberEntry(
    country: 'European Union (all member states)',
    regions: [
      'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU',
      'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE',
    ],
    general: '112',
    note: 'Some countries also keep their own national numbers.',
  ),
  EmergencyNumberEntry(
    country: 'United Kingdom',
    regions: ['GB'],
    general: '999',
    note: '112 also works.',
  ),
  EmergencyNumberEntry(
    country: 'United States and Canada',
    regions: ['US', 'CA'],
    general: '911',
  ),
  EmergencyNumberEntry(
    country: 'Australia',
    regions: ['AU'],
    general: '000',
    note: '112 works from mobile phones.',
  ),
  EmergencyNumberEntry(
    country: 'New Zealand',
    regions: ['NZ'],
    general: '111',
  ),
  EmergencyNumberEntry(
    country: 'India',
    regions: ['IN'],
    general: '112',
    police: '100',
    fire: '101',
    note: 'Ambulance numbers differ by state.',
  ),
  EmergencyNumberEntry(
    country: 'Japan',
    regions: ['JP'],
    police: '110',
    ambulance: '119',
    fire: '119',
  ),
  EmergencyNumberEntry(
    country: 'Singapore',
    regions: ['SG'],
    police: '999',
    ambulance: '995',
    fire: '995',
  ),
  EmergencyNumberEntry(
    country: 'South Africa',
    regions: ['ZA'],
    general: '112',
    police: '10111',
    ambulance: '10177',
    note: '112 is for mobile phones.',
  ),
];
