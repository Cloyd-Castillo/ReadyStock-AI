// English / Filipino text for the whole app (D15). Pure Dart, no packages.
//
// Every entry is ('English', 'Filipino'). Placeholders look like {name} and
// are filled in by tr(). Stored values (categories, units, priorities) stay
// in English in the data; trLabel() shows them in the current language.
// Filipino wording: plain, everyday Filipino; to be reviewed by the owner.

import 'help_content.dart';

/// The two values of the `language` setting.
const String english = 'English';
const String filipino = 'Filipino';

/// The language the app is showing. Screens read it through [tr]; the app
/// root listens to it and rebuilds everything when it changes.
final LanguageController appLanguage = LanguageController();

/// Holds the current language and tells listeners when it changes.
class LanguageController {
  String _value = english;
  final List<void Function()> _listeners = [];

  String get value => _value;

  set value(String language) {
    if (language == _value) return;
    _value = language;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);
}

/// Switches the app to the `language` setting (unknown values mean English).
void setAppLanguage(String language) =>
    appLanguage.value = language == filipino ? filipino : english;

/// Text for [key] in the current language, with {placeholders} filled in.
String tr(String key, [Map<String, Object?> args = const {}]) =>
    translate(appLanguage.value, key, args);

/// Like [tr], but picks `key.one` for 1 and `key.other` otherwise, and
/// fills in {count}.
String trCount(String key, int count, [Map<String, Object?> args = const {}]) =>
    tr(count == 1 ? '$key.one' : '$key.other', {'count': count, ...args});

/// A stored value (category, unit, priority, language) in the current
/// language; unknown values are shown as they are.
String trLabel(String value) => translateLabel(appLanguage.value, value);

/// Text for [key] in [language]. Used directly by the store, which writes
/// notifications and history in the language saved in settings.
String translate(
  String language,
  String key, [
  Map<String, Object?> args = const {},
]) {
  final entry = appStrings[key] ?? helpStrings[key];
  assert(entry != null, 'Missing text for "$key" in lib/utils/strings.dart');
  if (entry == null) return key;
  var text = language == filipino ? entry.$2 : entry.$1;
  for (final MapEntry(:key, :value) in args.entries) {
    text = text.replaceAll('{$key}', '$value');
  }
  return text;
}

/// [trLabel] for a given [language].
String translateLabel(String language, String value) =>
    appStrings.containsKey('label.$value')
    ? translate(language, 'label.$value')
    : value;

/// All text: key -> (English, Filipino).
const Map<String, (String, String)> appStrings = {
  // Common
  'common.error': ('Something went wrong.', 'May nangyaring mali.'),
  'common.tryAgain': ('Try again', 'Subukan ulit'),
  'common.viewAll': ('View All →', 'Tingnan Lahat →'),
  'common.cancel': ('Cancel', 'Kanselahin'),
  'common.ok': ('OK', 'OK'),
  'common.continue': ('Continue', 'Ituloy'),
  'common.delete': ('Delete', 'Burahin'),
  'common.add': ('Add', 'Idagdag'),
  'common.remove': ('Remove', 'Alisin'),
  // Dashboard
  'dash.recentActivity': ('Recent Activity', 'Mga Huling Ginawa'),
  'dash.allStocked': (
    'All supplies are well stocked.',
    'Sapat ang lahat ng supply.',
  ),
  'dash.essential': ('Essential Supplies', 'Pinakamahalagang Supply'),
  'dash.noneAdded': ('None added yet', 'Wala pang naidagdag'),
  'dash.ready': ('{ready}/{total} Ready!', '{ready}/{total} Handa na!'),
  'dash.noActivity': (
    'No activity yet. Add a supply to get started.',
    'Wala pang aktibidad. Magdagdag ng supply para magsimula.',
  ),
  'dash.overview': ('Inventory Overview', 'Buod ng Imbentaryo'),
  'dash.totalItems': ('Total Items', 'Kabuuang Item'),
  // Stock status
  'status.available': ('Available', 'Mayroon'),
  'status.low': ('Low Stock', 'Paubos Na'),
  'status.out': ('Out of Stock', 'Ubos Na'),
  // Readiness card
  'readiness.title': ('Readiness', 'Kahandaan'),
  'readiness.disasterOn': ('Disaster mode is on', 'Naka-on ang disaster mode'),
  'readiness.setNeeds': (
    'Set the daily need per person on your supplies to see how ready you are.',
    'Ilagay ang kailangan bawat tao kada araw sa iyong mga supply para makita kung gaano kayo kahanda.',
  ),
  'readiness.cardShort': (
    'Not enough for {people} for {days}. Check what to restock.',
    'Kulang para sa {people} sa loob ng {days}. Tingnan kung ano ang dapat bilhin.',
  ),
  'readiness.cardEnough': (
    'Supplies for {people} for {days}',
    'May supply para sa {people} sa loob ng {days}',
  ),
  // Dates
  'month.1': ('Jan', 'Ene'),
  'month.2': ('Feb', 'Peb'),
  'month.3': ('Mar', 'Mar'),
  'month.4': ('Apr', 'Abr'),
  'month.5': ('May', 'May'),
  'month.6': ('Jun', 'Hun'),
  'month.7': ('Jul', 'Hul'),
  'month.8': ('Aug', 'Ago'),
  'month.9': ('Sep', 'Set'),
  'month.10': ('Oct', 'Okt'),
  'month.11': ('Nov', 'Nob'),
  'month.12': ('Dec', 'Dis'),
  'time.today': ('Today, {time}', 'Ngayon, {time}'),
  'time.yesterday': ('Yesterday, {time}', 'Kahapon, {time}'),
  // Counts ({count} is filled in by trCount)
  'count.people.one': ('1 person', '1 tao'),
  'count.people.other': ('{count} people', '{count} tao'),
  'count.days.one': ('1 day', '1 araw'),
  'count.days.other': ('{count} days', '{count} araw'),
  // Forecast text
  'insight.noUsage': ('No usage yet', 'Wala pang nagamit'),
  'insight.lessThanDay': ('Less than a day', 'Wala pang isang araw'),
  'insight.aboutDays.one': ('About 1 day', 'Mga 1 araw'),
  'insight.aboutDays.other': ('About {count} days', 'Mga {count} araw'),
  'insight.perDay': (
    'About {amount} {unit} a day',
    'Mga {amount} {unit} kada araw',
  ),
  // Stored values shown in the current language
  'label.Disaster Kit': ('Disaster Kit', 'Disaster Kit'),
  'label.Food': ('Food', 'Pagkain'),
  'label.Medical': ('Medical', 'Gamot'),
  'label.Tools': ('Tools', 'Kagamitan'),
  'label.Others': ('Others', 'Iba pa'),
  'label.All': ('All', 'Lahat'),
  'label.Supply': ('Supply', 'Supply'),
  'label.Pieces': ('Pieces', 'Piraso'),
  'label.Packs': ('Packs', 'Pakete'),
  'label.Bottles': ('Bottles', 'Bote'),
  'label.Cans': ('Cans', 'Lata'),
  'label.Boxes': ('Boxes', 'Kahon'),
  'label.Kits': ('Kits', 'Kit'),
  'label.Sacks': ('Sacks', 'Sako'),
  'label.Essential': ('Essential', 'Pinakamahalaga'),
  'label.Important': ('Important', 'Mahalaga'),
  'label.English': ('English', 'English'),
  'label.Filipino': ('Filipino', 'Filipino'),
  // Readiness screen
  'disaster.title': ('Disaster Mode', 'Disaster Mode'),
  'disaster.subtitle': (
    'Turn on during an emergency to get a daily ration plan.',
    'I-on kapag may sakuna para makakuha ng plano ng rasyon kada araw.',
  ),
  'score.readyFor': (
    'Ready for {people} for {days}',
    'Handa para sa {people} sa loob ng {days}',
  ),
  'score.low': (
    'Below 70%. Restock the items below.',
    'Mababa sa 70%. Bilhin ang mga item sa ibaba.',
  ),
  'score.good': (
    'Good. Keep your supplies topped up.',
    'Mabuti. Panatilihing puno ang inyong supply.',
  ),
  'score.settingsHint': (
    'Change household size and days in Settings.',
    'Palitan ang bilang ng tao at araw sa Settings.',
  ),
  'insight.left': ('{amount} {unit} left', '{amount} {unit} na lang'),
  'insight.outOfStock': ('Out of stock', 'Ubos na'),
  'relief.title': ('Relief Plan', 'Plano Hanggang May Tulong'),
  'relief.setNeeds': (
    'Set the daily need per person on your Water and Food supplies to get a ration plan.',
    'Ilagay ang kailangan bawat tao kada araw sa inyong Tubig at Pagkain para makakuha ng plano ng rasyon.',
  ),
  'relief.expectedIn': ('Relief expected in', 'Inaasahang tulong sa loob ng'),
  'relief.full': (
    'Full rations every day until relief.',
    'Buong rasyon araw-araw hanggang dumating ang tulong.',
  ),
  'relief.cuts': (
    'Smallest cuts that last until relief, for {people}.',
    'Pinakamaliit na bawas para umabot hanggang dumating ang tulong, para sa {people}.',
  ),
  'relief.day': ('Day {day}', 'Araw {day}'),
  'relief.days': ('Day {from}–{to}', 'Araw {from}–{to}'),
  'relief.amount': (
    '{name}: {amount} {unit} a day ({percent}%)',
    '{name}: {amount} {unit} kada araw ({percent}%)',
  ),
  'relief.none': (
    'No plan lasts {days}, even at half rations. Restock needed.',
    'Walang planong aabot ng {days}, kahit kalahating rasyon. Kailangang bumili.',
  ),
  'relief.short': (
    '{name}: have {have} {unit}, need at least {need}',
    '{name}: may {have} {unit}, kailangan ng hindi bababa sa {need}',
  ),
  'rations.title': ('Make It Last', 'Pagkasyahin'),
  'rations.allLast': (
    'Other supplies should last {days}.',
    'Aabot ang ibang supply nang {days}.',
  ),
  'rations.perDay': (
    'Use {amount} {unit} a day',
    'Gumamit ng {amount} {unit} kada araw',
  ),
  'rations.lessThanOne': ('Less than 1 a day', 'Wala pang 1 kada araw'),
  'urgent.title': ('Most Urgent', 'Pinakakailangan'),
  'waste.title': ('Use First', 'Unahing Gamitin'),
  'waste.expired': ('Expired', 'Expired na'),
  'waste.expiresIn': ('Expires in {days}', 'Mag-e-expire sa loob ng {days}'),
  'waste.amount': (
    '{amount} {unit} may go to waste',
    '{amount} {unit} ang maaaring masayang',
  ),
  'daysLeft.title': ('Days Left', 'Ilang Araw Pa'),
  'daysLeft.empty': ('No supplies yet.', 'Wala pang supply.'),
  // Shopping list
  'shopping.title': ('Shopping List', 'Listahan ng Bibilhin'),
  'shopping.add': ('Add Item', 'Magdagdag'),
  'shopping.copy': ('Copy to Share', 'Kopyahin para Ibahagi'),
  'shopping.clear': ('Clear Checked', 'Alisin ang Nabili Na'),
  'shopping.copied': (
    'Shopping list copied. Paste it in a message to share it.',
    'Nakopya ang listahan. I-paste sa mensahe para ibahagi.',
  ),
  'shopping.setNeeds': (
    'Set the daily need per person on your supplies to see what to buy.',
    'Ilagay ang kailangan bawat tao kada araw sa inyong mga supply para makita kung ano ang bibilhin.',
  ),
  'shopping.nothing': (
    'Nothing to restock for {people} for {days}.',
    'Walang kailangang bilhin para sa {people} sa loob ng {days}.',
  ),
  'shopping.added': ('Added by you', 'Idinagdag mo'),
  'shopping.haveNeed': (
    'Have {have}, need {need} {unit}',
    'May {have}, kailangan {need} {unit}',
  ),
  'shopping.buy': ('Buy {amount}', 'Bumili ng {amount}'),
  'shopping.nameRequired': ('Enter a name', 'Ilagay ang pangalan'),
  'shopping.dialogTitle': ('Add to Shopping List', 'Idagdag sa Listahan'),
  'shopping.itemLabel': ('Item', 'Item'),
  'shopping.itemHint': ('e.g. AA Batteries', 'hal. AA na baterya'),
  'shopping.quantityLabel': ('Quantity (opt.)', 'Dami (opsyonal)'),
  'shopping.shareTitle': (
    'ReadyStock shopping list',
    'Listahan ng bibilhin (ReadyStock)',
  ),
  // Item details
  'details.title': ('Item Details', 'Detalye ng Item'),
  'details.edit': ('Edit', 'I-edit'),
  'details.unusualTitle': ('Unusual amount', 'Kakaibang dami'),
  'details.unusualBody': (
    'Deducting {amount} {unit} is much different from your usual use of {name}. Continue?',
    'Malayo ang pagbawas ng {amount} {unit} sa karaniwan mong gamit ng {name}. Ituloy?',
  ),
  'details.amountError': (
    'Enter a whole number of 1 or more.',
    'Maglagay ng buong numero na 1 pataas.',
  ),
  'details.amountLabel': ('Amount ({unit})', 'Dami ({unit})'),
  'details.addStock': ('Add Stock', 'Magdagdag'),
  'details.deductStock': ('Deduct Stock', 'Magbawas'),
  'details.deleteTitle': ('Delete supply?', 'Burahin ang supply?'),
  'details.deleteBody': (
    '"{name}" will be removed. Its usage history is kept.',
    'Aalisin ang "{name}". Mananatili ang kasaysayan ng paggamit nito.',
  ),
  'details.deleted': ('Supply deleted.', 'Nabura ang supply.'),
  'details.noExpiry': ('No Exp. Date', 'Walang Expiry'),
  'details.runningOut': ('Running Out Soon', 'Malapit Nang Maubos'),
  'details.stockInfo': ('Stock Information', 'Impormasyon ng Stock'),
  'details.remaining': ('Remaining Quantity', 'Natitirang Dami'),
  'details.minStock': ('Minimum Stock', 'Pinakamababang Stock'),
  'details.notSet': ('Not set', 'Hindi nakatakda'),
  'details.expiry': ('Expiration Date', 'Petsa ng Expiry'),
  'details.dailyNeed': (
    'Daily Need per Person',
    'Kailangan Bawat Tao Kada Araw',
  ),
  'details.quickActions': ('Quick Actions', 'Mabilisang Gawain'),
  'details.notes': ('Notes', 'Tala'),
  'details.noNotes': ('No notes.', 'Walang tala.'),
  'details.forecast': ('Usage Forecast', 'Tantiya ng Paggamit'),
  'details.averageUse': ('Average Use', 'Karaniwang Gamit'),
  'details.wasteWarning': (
    'About {amount} {unit} may expire before they are used. Use or donate them first.',
    'Mga {amount} {unit} ang maaaring mag-expire bago magamit. Unahing gamitin o ipamigay.',
  ),
  // Add / edit supply form
  'form.added': ('Supply added.', 'Naidagdag ang supply.'),
  'form.updated': ('Supply updated.', 'Na-update ang supply.'),
  'form.addTitle': ('Add Supply', 'Magdagdag ng Supply'),
  'form.editTitle': ('Edit Supply', 'I-edit ang Supply'),
  'form.name': ('Item Name *', 'Pangalan ng Item *'),
  'form.nameHint': ('e.g. Water', 'hal. Tubig'),
  'form.nameRequired': (
    'Please enter an item name.',
    'Pakilagay ang pangalan ng item.',
  ),
  'form.nameTooLong': (
    'Name must be at most 100 characters.',
    'Hanggang 100 titik lang ang pangalan.',
  ),
  'form.category': ('Category', 'Kategorya'),
  'form.quantity': ('Quantity *', 'Dami *'),
  'form.quantityError': (
    'Enter a whole number from {min} to 1000000.',
    'Maglagay ng buong numero mula {min} hanggang 1000000.',
  ),
  'form.unit': ('Unit', 'Yunit'),
  'form.priority': ('Priority Label', 'Antas ng Kahalagahan'),
  'form.minStock': ('Min. Stock (opt.)', 'Pinakamababang Stock (opsyonal)'),
  'form.wholeNumber': ('Enter a whole number.', 'Maglagay ng buong numero.'),
  'form.expiry': ('Expiry Date (opt.)', 'Petsa ng Expiry (opsyonal)'),
  'form.selectDate': ('Select Date', 'Pumili ng Petsa'),
  'form.dailyNeed': (
    'Daily Need per Person (opt.)',
    'Kailangan Bawat Tao Kada Araw (opsyonal)',
  ),
  'form.dailyNeedHint': ('e.g. 2', 'hal. 2'),
  'form.dailyNeedSuffix': ('{unit} / person / day', '{unit} / tao / araw'),
  'form.dailyNeedHelp': (
    'How much one person uses in a day. Used for your readiness score.',
    'Gaano karami ang nagagamit ng isang tao sa isang araw. Ginagamit sa readiness score.',
  ),
  'form.dailyNeedError': (
    'Enter a number above 0 and at most 1000.',
    'Maglagay ng numerong higit sa 0 at hindi lalampas sa 1000.',
  ),
  'form.notes': ('Notes (opt.)', 'Tala (opsyonal)'),
  'form.notesHint': (
    'Enter additional notes...',
    'Maglagay ng iba pang tala...',
  ),
  'form.saveChanges': ('Save Changes', 'I-save ang Pagbabago'),
  'form.saveItem': ('Save Item', 'I-save ang Item'),
  // Inventory, history, notifications
  'inventory.title': ('Inventory', 'Imbentaryo'),
  'inventory.search': ('Search supplies...', 'Maghanap ng supply...'),
  'inventory.noResults': ('No supplies found.', 'Walang nakitang supply.'),
  'inventory.empty': (
    'No supplies yet. Tap + to add one.',
    'Wala pang supply. Pindutin ang + para magdagdag.',
  ),
  'history.title': ('Usage History', 'Kasaysayan ng Paggamit'),
  'history.empty': (
    'No usage history yet.',
    'Wala pang kasaysayan ng paggamit.',
  ),
  'notifications.title': ('Notifications', 'Mga Abiso'),
  'notifications.empty': ('No notifications', 'Walang abiso'),
  'notifications.clear': ('Clear', 'Burahin Lahat'),
  // Settings
  'settings.title': ('Settings', 'Settings'),
  'settings.numberError': (
    'Enter a whole number from {min} to {max}.',
    'Maglagay ng buong numero mula {min} hanggang {max}.',
  ),
  'settings.householdSection': ('Household', 'Sambahayan'),
  'settings.household': ('Household Size', 'Bilang ng Tao sa Bahay'),
  'settings.householdLabel': ('Number of people', 'Bilang ng tao'),
  'settings.targetDays': ('Days to Prepare For', 'Ilang Araw ang Paghahandaan'),
  'settings.targetDaysLabel': ('Number of days', 'Bilang ng araw'),
  'settings.lastOne': (
    'Supplies should last 1 day',
    'Dapat umabot ang supply nang 1 araw',
  ),
  'settings.lastMany': (
    'Supplies should last {days} days',
    'Dapat umabot ang supply nang {days} araw',
  ),
  'settings.disasterOn': (
    'On: showing daily ration suggestions',
    'Naka-on: may mungkahing rasyon kada araw',
  ),
  'settings.disasterOff': (
    'Turn on during an emergency for ration suggestions',
    'I-on kapag may sakuna para sa mungkahing rasyon',
  ),
  'settings.notificationSection': ('Notification', 'Abiso'),
  'settings.notificationsSubtitle': (
    'Receive inventory alerts',
    'Makatanggap ng abiso tungkol sa imbentaryo',
  ),
  'settings.language': ('Language', 'Wika'),
  'settings.selectLanguage': ('Select Language', 'Pumili ng Wika'),
  'settings.dataSection': ('Manage Data', 'Pamahalaan ang Data'),
  'settings.backup': ('Back Up', 'I-back Up'),
  'settings.backupSubtitle': (
    'Copy a backup of your data to the clipboard',
    'Kopyahin ang backup ng iyong data sa clipboard',
  ),
  'settings.backupDone': (
    'Backup copied to clipboard ({supplies} supplies, {history} history entries).',
    'Nakopya ang backup sa clipboard ({supplies} supply, {history} tala ng kasaysayan).',
  ),
  'settings.clear': ('Clear Data', 'Burahin ang Data'),
  'settings.clearSubtitle': (
    'Clear application data',
    'Burahin ang data ng app',
  ),
  'settings.clearTitle': ('Clear Data?', 'Burahin ang Data?'),
  'settings.clearBody': (
    'This permanently deletes all supplies, usage history and notifications. This cannot be undone.',
    'Permanenteng mabubura ang lahat ng supply, kasaysayan ng paggamit at abiso. Hindi na ito maibabalik.',
  ),
  'settings.clearConfirm': ('Clear', 'Burahin'),
  'settings.cleared': ('All data cleared.', 'Nabura ang lahat ng data.'),
  'settings.demo': ('Load Demo Data', 'I-load ang Demo Data'),
  'settings.demoSubtitle': (
    'For presentations: 90 days of sample supplies and usage',
    'Para sa presentasyon: 90 araw ng sample na supply at paggamit',
  ),
  'settings.demoTitle': ('Load demo data?', 'I-load ang demo data?'),
  'settings.demoBody': (
    'This replaces all supplies, usage history, notifications and the shopping list on this phone with sample data for a household of 5. The last day of the sample becomes today. This cannot be undone.',
    'Papalitan nito ang lahat ng supply, kasaysayan ng paggamit, abiso at listahan ng bibilhin sa phone na ito ng sample na data para sa sambahayang may 5 tao. Ang huling araw ng sample ay magiging ngayong araw. Hindi na ito maibabalik.',
  ),
  'settings.demoConfirm': ('Load', 'I-load'),
  'settings.demoLoaded': (
    'Demo data loaded: {count} supplies.',
    'Na-load ang demo data: {count} na supply.',
  ),
  'demo.inHousehold': (
    'Leave the family household first: demo data would be shared with everyone in it.',
    'Umalis muna sa sambahayan sa Family Sync: maibabahagi ang demo data sa lahat ng kasali.',
  ),
  'demo.invalid': (
    'The demo data could not be read.',
    'Hindi mabasa ang demo data.',
  ),
  'settings.aboutSection': ('About', 'Tungkol'),
  'settings.about': ('About ReadyStock', 'Tungkol sa ReadyStock'),
  'settings.aboutSubtitle': (
    'Application information',
    'Impormasyon tungkol sa app',
  ),
  'settings.legalese': (
    'Inventory Management Application',
    'App para sa Pamamahala ng Imbentaryo',
  ),
  // Store: errors shown to the user
  'error.unreadable': (
    'Saved data could not be read.',
    'Hindi mabasa ang naka-save na data.',
  ),
  'error.notFound': ('Supply not found', 'Hindi makita ang supply'),
  'error.name': (
    'Name is required and must be at most 100 characters',
    'Kailangan ang pangalan at hanggang 100 titik lang',
  ),
  'error.quantity': (
    'Quantity must be a whole number from {min} to {max}',
    'Ang dami ay dapat buong numero mula {min} hanggang {max}',
  ),
  'error.minStock': (
    'Min. stock must be a whole number from 0 to {max}',
    'Ang pinakamababang stock ay dapat buong numero mula 0 hanggang {max}',
  ),
  'error.expiry': (
    'Expiry date must be a valid date between 2000 and 2100',
    'Ang expiry ay dapat tamang petsa mula 2000 hanggang 2100',
  ),
  'error.notes': (
    'Notes must be text of at most 1000 characters',
    'Hanggang 1000 titik lang ang tala',
  ),
  'error.dailyNeed': (
    'Daily need per person must be a number above 0 and at most {max}',
    'Ang kailangan bawat tao kada araw ay dapat higit sa 0 at hindi lalampas sa {max}',
  ),
  'error.duplicate': (
    'A supply with this name already exists',
    'May supply na sa pangalang ito',
  ),
  'error.amount': (
    'Amount must be a whole number from 1 to {max}',
    'Ang dami ay dapat buong numero mula 1 hanggang {max}',
  ),
  'error.notEnough': (
    'Not enough stock: only {amount} available.',
    'Kulang ang stock: {amount} na lang ang mayroon.',
  ),
  'error.limit': (
    'Quantity limit exceeded',
    'Lampas na sa pinakamataas na dami',
  ),
  'error.reliefDays': (
    'Days until relief must be from {min} to {max}',
    'Ang bilang ng araw bago dumating ang tulong ay dapat mula {min} hanggang {max}',
  ),
  'error.settingRange': (
    '{label} must be a whole number from {min} to {max}',
    'Ang {label} ay dapat buong numero mula {min} hanggang {max}',
  ),
  'error.notOnList': (
    'Item is not on the shopping list',
    'Wala sa listahan ng bibilhin ang item',
  ),
  // Store: supply labels and history
  'supply.expiry': ('Exp: {date}', 'Exp: {date}'),
  'history.added': ('Added {amount} {name}', 'Nagdagdag ng {amount} {name}'),
  'history.used': ('Used {amount} {name}', 'Gumamit ng {amount} {name}'),
  'history.addedUnit': (
    'Added {amount} {unit} of {name}',
    'Nagdagdag ng {amount} {unit} ng {name}',
  ),
  'history.usedUnit': (
    'Used {amount} {unit} of {name}',
    'Gumamit ng {amount} {unit} ng {name}',
  ),
  // Store: dashboard alerts and notifications
  'dash.outAlert': ('{name} is out of stock!', 'Ubos na ang {name}!'),
  'dash.lowAlert': ('{name} is running low!', 'Paubos na ang {name}!'),
  'notify.outTitle': ('{name} is out of stock', 'Ubos na ang {name}'),
  'notify.outBody': ('Please restock soon.', 'Pakibili agad.'),
  'notify.availableTitle': ('{name} is now available', 'Mayroon nang {name}'),
  'notify.availableBody': (
    '{amount} {unit} in stock',
    '{amount} {unit} ang mayroon',
  ),
  'notify.lowTitle': ('{name} is low', 'Paubos na ang {name}'),
  'notify.lowBody': (
    'Only {amount} {unit} left',
    '{amount} {unit} na lang ang natitira',
  ),
  'notify.expiredTitle': ('{name} has expired', 'Expired na ang {name}'),
  'notify.expiringTitle': (
    '{name} is near expiration',
    'Malapit nang mag-expire ang {name}',
  ),
  'notify.expiredBody': ('Expired on {date}', 'Nag-expire noong {date}'),
  'notify.expiringBody': ('Expires on {date}', 'Mag-e-expire sa {date}'),
  'agent.lessThanDay': ('less than a day', 'wala pang isang araw'),
  'agent.days.one': ('about 1 day', 'mga 1 araw'),
  'agent.days.other': ('about {count} days', 'mga {count} araw'),
  'agent.forecastTitle': (
    '{name} may run out in {days}',
    'Maaaring maubos ang {name} sa loob ng {days}',
  ),
  'agent.forecastBody': (
    'You use about {rate} {unit} a day. Restock soon.',
    'Mga {rate} {unit} ang nagagamit mo kada araw. Bumili agad.',
  ),
  'agent.wasteTitle': ('Use {name} first', 'Unahing gamitin ang {name}'),
  'settings.help': ('Help & Guide', 'Tulong at Gabay'),
  'settings.helpSubtitle': (
    'How to use the app, tutorial and common problems',
    'Paano gamitin ang app, tutorial at karaniwang problema',
  ),
  // Help & Guide screen
  'help.title': ('Help & Guide', 'Tulong at Gabay'),
  'help.search': ('Search help...', 'Maghanap sa tulong...'),
  'help.guides': ('Guides', 'Mga Gabay'),
  'help.problems': ('Common Problems', 'Karaniwang Problema'),
  'help.noResults': (
    'Nothing found. Try another word.',
    'Walang nakita. Subukan ang ibang salita.',
  ),
  'help.replayTitle': ('Tutorial', 'Tutorial'),
  'help.replayBody': (
    'Watch the whole tutorial again, or just one part. You can skip anytime.',
    'Panoorin ulit ang buong tutorial o isang bahagi lang. Puwede mo itong laktawan anumang oras.',
  ),
  'help.replayAll': ('Replay tutorial', 'Ulitin ang tutorial'),
  'help.section.dashboard': ('Dashboard', 'Dashboard'),
  'help.section.supplies': ('Supplies and stock', 'Supply at stock'),
  'help.section.tabs': ('History and alerts', 'Kasaysayan at abiso'),
  'help.section.readiness': ('Readiness', 'Kahandaan'),
  'help.section.help': ('Finding help', 'Saan ang tulong'),
  'help.section.typhoon': ('Typhoon alerts', 'Abiso sa bagyo'),
  'help.open': ('Help', 'Tulong'),
  // Tutorial
  'tutorial.progress': ('Step {step} of {total}', 'Hakbang {step} sa {total}'),
  'tutorial.next': ('Next', 'Susunod'),
  'tutorial.skip': ('Skip', 'Laktawan'),
  'tutorial.showMe': ('Show me', 'Ipakita'),
  'tutorial.done': ('Done', 'Tapos na'),
  'tutorial.language.title': (
    'Welcome to ReadyStock',
    'Maligayang pagdating sa ReadyStock',
  ),
  'tutorial.language.body': (
    'Choose your language. You can change it later in Settings.',
    'Piliin ang iyong wika. Puwede mo itong palitan sa Settings.',
  ),
  'tutorial.household.title': ('Your household', 'Ang inyong sambahayan'),
  'tutorial.household.body': (
    'How many people live with you, and how many days should your supplies last? This sets your readiness score.',
    'Ilan kayo sa bahay, at ilang araw dapat tumagal ang inyong supply? Ito ang batayan ng inyong readiness score.',
  ),
  'tutorial.dashboard.title': ('Your dashboard', 'Ang iyong dashboard'),
  'tutorial.dashboard.body': (
    'Here you see how many items you have and which ones are low or out. Below are your essential supplies and the Readiness card.',
    'Dito makikita kung ilan ang iyong mga item at alin ang paubos o ubos na. Sa ibaba ang pinakamahalagang supply at ang Readiness card.',
  ),
  'tutorial.add.title': ('Add a supply', 'Magdagdag ng supply'),
  'tutorial.add.body': (
    'Tap + to add your first supply.',
    'Pindutin ang + para idagdag ang una mong supply.',
  ),
  'tutorial.add.doing': (
    'Fill in a name (e.g. Water), the quantity and the daily need per person, then tap Save Item.',
    'Ilagay ang pangalan (hal. Tubig), ang dami at ang kailangan bawat tao kada araw, saka pindutin ang I-save ang Item.',
  ),
  'tutorial.open.title': ('Open your item', 'Buksan ang iyong item'),
  'tutorial.open.body': (
    'Your supply is on the list. Tap it to see its details.',
    'Nasa listahan na ang iyong supply. Pindutin ito para makita ang detalye.',
  ),
  'tutorial.open.doing': ('Tap your new item.', 'Pindutin ang bago mong item.'),
  'tutorial.deduct.title': ('Use some stock', 'Gumamit ng stock'),
  'tutorial.deduct.body': (
    'When you use an item, record it. Tap Deduct Stock.',
    'Kapag gumamit ka ng item, itala ito. Pindutin ang Magbawas.',
  ),
  'tutorial.deduct.doing': (
    'Enter 1 and tap OK.',
    'Ilagay ang 1 at pindutin ang OK.',
  ),
  'tutorial.daysLeft.title': ('Days left', 'Ilang araw pa'),
  'tutorial.daysLeft.body': (
    'From what you use, the app estimates how many days your stock will last. The more you record, the better the estimate.',
    'Mula sa iyong paggamit, tinatantiya ng app kung ilang araw pa tatagal ang stock. Mas maraming tala, mas tumpak ang tantiya.',
  ),
  'tutorial.history.title': ('Usage history', 'Kasaysayan ng paggamit'),
  'tutorial.history.body': (
    'Every time you add or use stock, it is listed here.',
    'Nakalista rito ang bawat pagdagdag at paggamit ng stock.',
  ),
  'tutorial.notifications.title': ('Notifications', 'Mga abiso'),
  'tutorial.notifications.body': (
    'Alerts appear here when items are low, out of stock, expiring, or about to run out.',
    'Lumalabas dito ang abiso kapag paubos, ubos na, malapit mag-expire, o malapit nang maubos ang item.',
  ),
  'tutorial.readiness.title': ('Readiness Assistant', 'Readiness Assistant'),
  'tutorial.readiness.body': (
    'Your readiness score, what to buy (shopping list), and Disaster Mode with a daily ration plan. Open it from the Readiness card on the dashboard.',
    'Ang inyong readiness score, ang bibilhin (listahan), at ang Disaster Mode na may plano ng rasyon kada araw. Buksan ito mula sa Readiness card sa dashboard.',
  ),
  'tutorial.help.title': ('Need help later?', 'Kailangan ng tulong?'),
  'tutorial.help.body': (
    'Open Help & Guide here in Settings, or tap ? on the dashboard. You can replay this tutorial there.',
    'Buksan ang Tulong at Gabay dito sa Settings, o pindutin ang ? sa dashboard. Doon mo rin mauulit ang tutorial na ito.',
  ),
  'tutorial.finish.title': ("You're all set!", 'Handa ka na!'),
  'tutorial.finish.body': (
    'That is the basics of ReadyStock.',
    'Iyan ang mga pangunahing gamit ng ReadyStock.',
  ),
  'tutorial.finish.samples': (
    'Keep the item you added during the tutorial ({names})?',
    'Itatago ba ang item na idinagdag mo sa tutorial ({names})?',
  ),
  'tutorial.finish.keep': ('Keep', 'Itago'),
  'tutorial.finish.delete': ('Delete', 'Burahin'),
  'tutorial.region.title': ('Typhoon alerts', 'Abiso sa bagyo'),
  'tutorial.region.body': (
    'Choose your region here. When you are online, the app warns you when a tropical cyclone comes near it.',
    'Piliin dito ang inyong rehiyon. Kapag may internet, babalaan ka ng app kapag may bagyong papalapit dito.',
  ),
  // F7 typhoon awareness
  'typhoon.nearTitle': (
    'Tropical cyclone {name} is near your region',
    'Malapit sa inyong rehiyon ang bagyong {name}',
  ),
  'typhoon.phTitle': (
    'Tropical cyclone {name} may affect the Philippines',
    'Maaaring tumama sa Pilipinas ang bagyong {name}',
  ),
  'typhoon.body': (
    'Alert level: {level}. Readiness: {score}%. Check your supplies. Check PAGASA for official advisories.',
    'Antas ng alerto: {level}. Kahandaan: {score}%. Suriin ang inyong supply. Tingnan ang PAGASA para sa opisyal na abiso.',
  ),
  'typhoon.bodyNoScore': (
    'Alert level: {level}. Check your supplies. Check PAGASA for official advisories.',
    'Antas ng alerto: {level}. Suriin ang inyong supply. Tingnan ang PAGASA para sa opisyal na abiso.',
  ),
  'typhoon.levelGreen': ('Green', 'Berde'),
  'typhoon.levelOrange': ('Orange', 'Kahel'),
  'typhoon.levelRed': ('Red', 'Pula'),
  'typhoon.snack': (
    'Typhoon alert: see Notifications.',
    'Abiso sa bagyo: tingnan ang Mga Abiso.',
  ),
  'typhoon.turnOn': ('Turn on Disaster Mode', 'I-on ang Disaster Mode'),
  'typhoon.turnedOn': ('Disaster Mode is on.', 'Naka-on na ang Disaster Mode.'),
  'typhoon.lastChecked': (
    'Typhoons last checked: {time}',
    'Huling pagsuri sa bagyo: {time}',
  ),
  'typhoon.neverChecked': (
    'Typhoons not checked yet (needs internet)',
    'Hindi pa nasusuri ang bagyo (kailangan ng internet)',
  ),
  'typhoon.noRegion': (
    'Set your region in Settings for alerts about nearby storms.',
    'Itakda ang inyong rehiyon sa Settings para sa abiso sa kalapit na bagyo.',
  ),
  'typhoon.source': (
    'Source: GDACS. Check PAGASA for official advisories.',
    'Pinagmulan: GDACS. Tingnan ang PAGASA para sa opisyal na abiso.',
  ),
  'settings.region': ('Region', 'Rehiyon'),
  'settings.regionNotSet': (
    'Not set (alerts only for strong storms)',
    'Hindi pa nakatakda (abiso lang sa malalakas na bagyo)',
  ),
  'settings.selectRegion': ('Select Region', 'Piliin ang Rehiyon'),
  // F8/F9 family sync
  'settings.familySection': ('Family', 'Pamilya'),
  'settings.family': ('Family Sync (optional)', 'Family Sync (opsyonal)'),
  'settings.familyOff': (
    'Share supplies with your household over Wi-Fi',
    'Ibahagi ang supply sa sambahayan gamit ang Wi-Fi',
  ),
  'settings.familySignedIn': (
    'Signed in as {name}',
    'Naka-sign in bilang {name}',
  ),
  'settings.familyHousehold': (
    '{household} (signed in as {name})',
    '{household} (naka-sign in bilang {name})',
  ),
  'tutorial.family.title': ('Family Sync', 'Family Sync'),
  'tutorial.family.body': (
    'Optional: share your supplies, history and shopping list with your household. Everyone sees the same stock. The app works fully without it.',
    'Opsyonal: ibahagi ang supply, kasaysayan at listahan ng bibilhin sa inyong sambahayan. Pare-pareho ang makikitang stock. Gumagana ang app kahit wala nito.',
  ),
  'help.section.family': ('Family Sync', 'Family Sync'),
  'sync.conflictTitle': (
    'Stock count conflict: please recount {name}',
    'Hindi tugma ang bilang: pakibilang ulit ang {name}',
  ),
  'sync.conflictBody': (
    'Your family used more than the count showed. Count what you have, then edit the quantity.',
    'Mas marami ang nagamit ng pamilya kaysa sa nakatalang bilang. Bilangin ang mayroon, saka i-edit ang dami.',
  ),
  'family.title': ('Family Sync', 'Family Sync'),
  'family.intro': (
    'Optional. Share your supplies, usage history and shopping list with your household. The app works fully without an account.',
    'Opsyonal. Ibahagi ang inyong supply, kasaysayan ng paggamit at listahan ng bibilhin sa sambahayan. Gumagana ang app kahit walang account.',
  ),
  'family.serverUrl': ('Server address', 'Address ng server'),
  'family.serverHint': ('e.g. 192.168.1.10:3000', 'hal. 192.168.1.10:3000'),
  'family.plainHttp': (
    'This connection is not encrypted (demo setup). Use it only on your home Wi-Fi.',
    'Hindi naka-encrypt ang koneksyong ito (pang-demo). Gamitin lang ito sa Wi-Fi ng inyong bahay.',
  ),
  'family.email': ('Email', 'Email'),
  'family.name': ('Your name', 'Pangalan mo'),
  'family.password': ('Password', 'Password'),
  'family.signIn': ('Sign In', 'Mag-sign In'),
  'family.register': ('Create Account', 'Gumawa ng Account'),
  'family.haveAccount': ('I have an account', 'May account na ako'),
  'family.newAccount': ('New account', 'Bagong account'),
  'family.signOut': ('Sign Out', 'Mag-sign Out'),
  'family.signedInAs': (
    'Signed in as {name} ({email})',
    'Naka-sign in bilang {name} ({email})',
  ),
  'family.noHousehold': (
    'Create a household, or join one with the invite code from a family member.',
    'Gumawa ng sambahayan, o sumali gamit ang invite code mula sa kapamilya.',
  ),
  'family.householdName': ('Household name', 'Pangalan ng sambahayan'),
  'family.create': ('Create Household', 'Gumawa ng Sambahayan'),
  'family.inviteCode': ('Invite code', 'Invite code'),
  'family.join': ('Join', 'Sumali'),
  'family.household': ('Household: {name}', 'Sambahayan: {name}'),
  'family.shareCode': (
    'Invite code for your family: {code}',
    'Invite code para sa pamilya: {code}',
  ),
  'family.copyCode': ('Copy invite code', 'Kopyahin ang invite code'),
  'family.codeCopied': ('Invite code copied.', 'Nakopya ang invite code.'),
  'family.members': ('Members', 'Mga miyembro'),
  'family.owner': ('{name} (owner)', '{name} (may-ari)'),
  'family.syncNow': ('Sync Now', 'I-sync Ngayon'),
  'family.synced': ('Up to date.', 'Updated na.'),
  'family.lastSynced': ('Last synced: {time}', 'Huling na-sync: {time}'),
  'family.neverSynced': ('Not synced yet', 'Hindi pa na-sync'),
  'family.pending': (
    'Changes waiting to be sent: {count}',
    'Mga pagbabagong naghihintay ipadala: {count}',
  ),
  'family.leave': ('Leave Household', 'Umalis sa Sambahayan'),
  'family.leaveTitle': ('Leave household?', 'Umalis sa sambahayan?'),
  'family.leaveBody': (
    'This phone keeps a copy of the supplies, but changes are no longer shared.',
    'Mananatili sa phone na ito ang kopya ng supply, pero hindi na maibabahagi ang mga pagbabago.',
  ),
  'family.error.offline': (
    "Can't reach the server. Check that this phone is on the same Wi-Fi, the server address is right, and the server is running.",
    'Hindi maabot ang server. Tiyaking nasa parehong Wi-Fi ang phone, tama ang address ng server, at tumatakbo ang server.',
  ),
  'family.error.badUrl': (
    'Enter the server address, e.g. 192.168.1.10:3000.',
    'Ilagay ang address ng server, hal. 192.168.1.10:3000.',
  ),
  'family.error.signedOut': ('Please sign in again.', 'Pakisign-in ulit.'),
  'family.error.badLogin': (
    'Email or password is incorrect.',
    'Mali ang email o password.',
  ),
  'family.error.emailTaken': (
    'An account with this email already exists. Sign in instead.',
    'May account na sa email na ito. Mag-sign in na lang.',
  ),
  'family.error.badCode': (
    'No household has this invite code.',
    'Walang sambahayan na may ganitong invite code.',
  ),
  'family.error.household': (
    'Your household changed on another phone. Open Family Sync again.',
    'Nagbago ang sambahayan mo sa ibang phone. Buksan ulit ang Family Sync.',
  ),
  'family.error.tooMany': (
    'Too many attempts. Try again in a few minutes.',
    'Masyadong maraming subok. Subukan ulit pagkalipas ng ilang minuto.',
  ),
  'family.error.invalid': (
    'Check what you entered and try again.',
    'Suriin ang inilagay mo at subukan ulit.',
  ),
  'family.error.server': (
    'The server had a problem. Try again later.',
    'Nagkaproblema ang server. Subukan ulit mamaya.',
  ),
  'family.error.email': ('Enter a valid email.', 'Maglagay ng tamang email.'),
  'family.error.password': (
    'Use 8 to 128 characters.',
    'Gumamit ng 8 hanggang 128 character.',
  ),
  'family.error.name': ('Enter a name.', 'Maglagay ng pangalan.'),
  'family.error.code': (
    'Enter the 6-character code.',
    'Ilagay ang 6-character na code.',
  ),
  'settings.regionNone': ('Not set', 'Hindi nakatakda'),
};
