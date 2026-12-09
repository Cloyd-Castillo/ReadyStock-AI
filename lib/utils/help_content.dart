// Help & Guide text (F12), English / Filipino. Pure Dart.
//
// Same i18n system as strings.dart: tr('guide.<id>.title') etc. Explanations
// are in plain words; the formulas stay in the paper. Phase 2 added typhoon
// alerts; Phase 3 added family sync.

/// Guide pages, in the order shown: `guide.<id>.title` / `.body`.
const List<String> helpGuides = [
  'dashboard',
  'inventory',
  'addSupply',
  'stock',
  'daysLeft',
  'readiness',
  'shopping',
  'rations',
  'notifications',
  'typhoon',
  'sync',
  'history',
  'settings',
];

/// Common problems: `faq.<id>.q` / `.a`.
const List<String> helpFaqs = [
  'noDaysLeft',
  'readinessEmpty',
  'cantDeduct',
  'unusual',
  'noPlan',
  'backup',
  'language',
  'sample',
  'typhoon',
  'syncSetup',
  'syncFailed',
  'syncConflict',
];

/// key -> (English, Filipino).
const Map<String, (String, String)> helpStrings = {
  // Guides
  'guide.dashboard.title': ('Dashboard', 'Dashboard'),
  'guide.dashboard.body': (
    'The first screen. It shows how many items you have, which ones are low or out of stock, your essential supplies, the Readiness card, and your latest activity. Tap "View All" to open the full list.',
    'Ang unang screen. Makikita rito kung ilan ang iyong mga item, alin ang paubos o ubos na, ang pinakamahalagang supply, ang Readiness card, at ang mga huling ginawa. Pindutin ang "Tingnan Lahat" para makita ang buong listahan.',
  ),
  'guide.inventory.title': ('Inventory', 'Imbentaryo'),
  'guide.inventory.body': (
    'All your supplies. Search by name, filter by category, and tap an item to see its details. Tap + to add a new supply.',
    'Lahat ng iyong supply. Maghanap ayon sa pangalan, piliin ang kategorya, at pindutin ang item para makita ang detalye. Pindutin ang + para magdagdag ng bagong supply.',
  ),
  'guide.addSupply.title': ('Adding a supply', 'Pagdagdag ng supply'),
  'guide.addSupply.body': (
    'Enter the name, category, quantity, unit and priority. Optional: minimum stock (for low-stock alerts), expiry date (for expiry alerts), and daily need per person (for the readiness score and ration plan). Example: water, 1 bottle per person per day.',
    'Ilagay ang pangalan, kategorya, dami, yunit at antas ng kahalagahan. Opsyonal: pinakamababang stock (para sa abiso kapag paubos), petsa ng expiry (para sa abiso bago mag-expire), at kailangan bawat tao kada araw (para sa readiness score at plano ng rasyon). Halimbawa: tubig, 1 bote bawat tao kada araw.',
  ),
  'guide.stock.title': (
    'Adding and using stock',
    'Pagdagdag at paggamit ng stock',
  ),
  'guide.stock.body': (
    'Open an item and tap "Add Stock" when you buy more, or "Deduct Stock" when you use some. Every change is saved in Usage History. If an amount is much bigger than usual, the app asks you to check it first.',
    'Buksan ang item at pindutin ang "Magdagdag" kapag bumili ka, o "Magbawas" kapag gumamit ka. Naitatala ang bawat pagbabago sa Kasaysayan ng Paggamit. Kapag mas malaki ang dami kaysa karaniwan, ipapasuri muna ito ng app.',
  ),
  'guide.daysLeft.title': ('Days left', 'Ilang araw pa'),
  'guide.daysLeft.body': (
    'The app learns how fast you use each item from your deductions and estimates how many days it will last. With a few days of use it takes an average; after about ten days of use it learns your trend. Items expected to run out within 3 days are marked "Running Out Soon".',
    'Natututo ang app kung gaano kabilis mong nagagamit ang bawat item mula sa iyong mga pagbawas, at tinatantiya kung ilang araw pa ito tatagal. Kapag ilang araw pa lang, average ang gamit; pagkalipas ng mga sampung araw ng paggamit, natututunan nito ang takbo ng iyong paggamit. Ang mga item na inaasahang mauubos sa loob ng 3 araw ay may markang "Malapit Nang Maubos".',
  ),
  'guide.readiness.title': ('Readiness score', 'Readiness score'),
  'guide.readiness.body': (
    'Shows how ready your household is for the number of days you chose in Settings. It compares what you have with what your household needs, counting essential items more. Below 70% means you should restock. Only items with a daily need per person are counted.',
    'Ipinapakita kung gaano kahanda ang inyong sambahayan para sa bilang ng araw na pinili mo sa Settings. Ikinukumpara nito ang mayroon ka sa kailangan ng inyong sambahayan, at mas binibigyang-halaga ang pinakamahalagang item. Kapag mababa sa 70%, dapat nang bumili. Ang mga item lang na may kailangan bawat tao kada araw ang kasama.',
  ),
  'guide.shopping.title': ('Shopping list', 'Listahan ng bibilhin'),
  'guide.shopping.body': (
    'On the Readiness screen. Items your household is short of appear automatically with how many to buy. Add your own items, tick them off as you shop, and tap "Copy to Share" to paste the list into a message.',
    'Nasa Readiness screen. Kusang lumalabas ang mga kulang na item at kung ilan ang bibilhin. Puwede kang magdagdag ng sarili mong item, lagyan ng tsek habang namimili, at pindutin ang "Kopyahin para Ibahagi" para i-paste ang listahan sa mensahe.',
  ),
  'guide.rations.title': (
    'Disaster mode and ration plan',
    'Disaster mode at plano ng rasyon',
  ),
  'guide.rations.body': (
    'Turn on Disaster Mode during an emergency. Set how many days until help or new supplies arrive, and the app plans daily water and food rations that last until then with the smallest cuts. If no plan can last, it tells you what to restock.',
    'I-on ang Disaster Mode kapag may sakuna. Ilagay kung ilang araw pa bago dumating ang tulong o bagong supply, at gagawa ang app ng plano ng rasyon ng tubig at pagkain kada araw na aabot hanggang doon nang may pinakamaliit na bawas. Kapag walang planong aabot, sasabihin nito kung ano ang dapat bilhin.',
  ),
  'guide.notifications.title': ('Notifications', 'Mga abiso'),
  'guide.notifications.body': (
    'Alerts for items that are low, out of stock, back in stock, expiring, likely to run out soon, or likely to expire before you use them. Swipe an alert left to remove it. You can turn alerts off in Settings.',
    'Mga abiso para sa item na paubos, ubos na, mayroon na ulit, malapit mag-expire, maaaring maubos agad, o maaaring mag-expire bago magamit. I-swipe pakaliwa ang abiso para alisin. Puwedeng i-off ang mga abiso sa Settings.',
  ),
  'guide.typhoon.title': ('Typhoon alerts', 'Abiso sa bagyo'),
  'guide.typhoon.body': (
    'Choose your region in Settings. When the app opens or you pull down to refresh the Readiness screen, and you are online, it checks for tropical cyclones (at most once an hour). If one is within about 500 km of your region, or is a strong storm (orange or red alert) for the Philippines, you get a notification with your readiness score and a button to turn on Disaster Mode. The data comes from GDACS, an international alert service; always check PAGASA for official advisories. Without internet the check is skipped, and everything else still works.',
    'Piliin ang inyong rehiyon sa Settings. Kapag binuksan ang app o hinila pababa ang Readiness screen para i-refresh, at may internet, sinusuri nito kung may bagyo (hanggang isang beses kada oras). Kapag may bagyong nasa mga 500 km mula sa inyong rehiyon, o malakas na bagyo (kahel o pulang alerto) para sa Pilipinas, makakatanggap ka ng abiso na may readiness score at button para i-on ang Disaster Mode. Galing ang data sa GDACS, isang pandaigdigang serbisyo ng alerto; laging tingnan ang PAGASA para sa opisyal na abiso. Kapag walang internet, nilalaktawan ang pagsuri, at gumagana pa rin ang lahat ng iba pa.',
  ),
  'guide.sync.title': ('Family Sync', 'Family Sync'),
  'guide.sync.body': (
    'Optional. A family member runs the ReadyStock server on a laptop; everyone connects on the same Wi-Fi. In Settings, Family Sync, enter the server address, then sign in or create an account. One person creates a household and shares its 6-character invite code; the others join with it. Supplies, usage history and the shopping list are then shared: everyone sees the same stock. The app syncs when it opens, a few seconds after each change, and when you tap Sync Now. Offline changes wait on the phone and are sent later. Items with the same name become one item. Leaving the household keeps a copy on your phone.',
    'Opsyonal. Patatakbuhin ng isang kapamilya ang ReadyStock server sa laptop; kokonekta ang lahat sa parehong Wi-Fi. Sa Settings, Family Sync, ilagay ang address ng server, saka mag-sign in o gumawa ng account. Gagawa ng sambahayan ang isang tao at ibabahagi ang 6-character na invite code nito; sasali ang iba gamit ito. Pagkatapos, magkakapareho na ang supply, kasaysayan ng paggamit at listahan ng bibilhin: pare-pareho ang makikitang stock. Nagsi-sync ang app kapag binuksan, ilang segundo pagkatapos ng bawat pagbabago, at kapag pinindot ang I-sync Ngayon. Ang mga pagbabago habang offline ay naghihintay sa phone at ipapadala mamaya. Nagiging iisang item ang mga item na magkapareho ang pangalan. Kapag umalis sa sambahayan, may kopya pa ring maiiwan sa phone mo.',
  ),
  'guide.history.title': ('Usage history', 'Kasaysayan ng paggamit'),
  'guide.history.body': (
    'A list of every time stock was added or used. The app uses it to estimate days left.',
    'Listahan ng bawat pagdagdag at paggamit ng stock. Ginagamit ito ng app para tantiyahin kung ilang araw pa tatagal ang supply.',
  ),
  'guide.settings.title': ('Settings', 'Settings'),
  'guide.settings.body': (
    'Set your household size and how many days to prepare for, turn Disaster Mode and alerts on or off, choose your region for typhoon alerts, change the language, back up or clear your data, and open this guide.',
    'Itakda ang bilang ng tao sa bahay at ilang araw ang paghahandaan, i-on o i-off ang Disaster Mode at mga abiso, piliin ang inyong rehiyon para sa abiso sa bagyo, palitan ang wika, mag-back up o burahin ang data, at buksan ang gabay na ito.',
  ),
  // Common problems
  'faq.noDaysLeft.q': (
    'Why is there no days-left estimate yet?',
    'Bakit wala pang tantiya kung ilang araw pa?',
  ),
  'faq.noDaysLeft.a': (
    'The estimate needs usage. Use "Deduct Stock" whenever you use the item and the estimate appears.',
    'Kailangan muna ng paggamit. Gamitin ang "Magbawas" tuwing gagamit ka ng item at lalabas ang tantiya.',
  ),
  'faq.readinessEmpty.q': (
    'Why is my readiness score empty or 0%?',
    'Bakit walang laman o 0% ang readiness score?',
  ),
  'faq.readinessEmpty.a': (
    'Set the daily need per person on your important items (edit the item) and check your household size in Settings. Items without a daily need are not counted. Expired items count as none.',
    'Ilagay ang kailangan bawat tao kada araw sa mahahalagang item (i-edit ang item) at suriin ang bilang ng tao sa Settings. Hindi kasama ang mga item na walang kailangan kada araw. Ang expired na item ay itinuturing na wala.',
  ),
  'faq.cantDeduct.q': (
    "Why can't I deduct stock?",
    'Bakit hindi ako makapagbawas ng stock?',
  ),
  'faq.cantDeduct.a': (
    'You cannot deduct more than you have. Check the remaining quantity, or add stock first.',
    'Hindi ka puwedeng magbawas nang higit sa mayroon ka. Suriin ang natitirang dami, o magdagdag muna ng stock.',
  ),
  'faq.unusual.q': (
    'Why does it ask about an "unusual amount"?',
    'Bakit nagtatanong tungkol sa "kakaibang dami"?',
  ),
  'faq.unusual.a': (
    'The amount is very different from how much you usually deduct, so it may be a typing mistake. Tap Continue if it is correct.',
    'Malayo ang dami sa karaniwan mong binabawas, kaya baka mali ang pagkaka-type. Pindutin ang Ituloy kung tama ito.',
  ),
  'faq.noPlan.q': (
    'Why is there no ration plan?',
    'Bakit walang plano ng rasyon?',
  ),
  'faq.noPlan.a': (
    'Turn on Disaster Mode, and set the daily need per person on your water and food items. If it says no plan lasts, even half rations run out before help arrives: restock the items listed.',
    'I-on ang Disaster Mode at ilagay ang kailangan bawat tao kada araw sa inyong tubig at pagkain. Kapag sinabing walang planong aabot, mauubos ang kahit kalahating rasyon bago dumating ang tulong: bilhin ang mga nakalistang item.',
  ),
  'faq.backup.q': ('How do I back up my data?', 'Paano mag-back up ng data?'),
  'faq.backup.a': (
    'Go to Settings, Back Up. A copy of your data is placed on the clipboard; paste it somewhere safe, like a note or a message to yourself.',
    'Pumunta sa Settings, I-back Up. Makokopya ang iyong data sa clipboard; i-paste ito sa ligtas na lugar, gaya ng note o mensahe sa sarili mo.',
  ),
  'faq.language.q': (
    'How do I change the language?',
    'Paano palitan ang wika?',
  ),
  'faq.language.a': (
    'Go to Settings, Language, and choose English or Filipino. The whole app changes right away.',
    'Pumunta sa Settings, Wika, at piliin ang English o Filipino. Agad na magbabago ang buong app.',
  ),
  'faq.sample.q': (
    'What is the sample item from the tutorial?',
    'Ano ang sample na item mula sa tutorial?',
  ),
  'faq.sample.a': (
    'The item you added during the tutorial. At the end you chose to keep or delete it; you can still edit or delete it like any other item.',
    'Ang item na idinagdag mo habang nasa tutorial. Sa dulo, pinili mong itago o burahin ito; puwede mo pa rin itong i-edit o burahin gaya ng ibang item.',
  ),
  'faq.typhoon.q': (
    'Why is a typhoon alert not showing?',
    'Bakit walang lumalabas na abiso sa bagyo?',
  ),
  'faq.typhoon.a': (
    'The check needs internet and runs at most once an hour. Set your region in Settings; without one, only strong storms for the Philippines are shown. Notifications must be on. The Readiness screen shows when it last checked. Always follow PAGASA advisories, even without an alert in the app.',
    'Kailangan ng internet ang pagsuri at hanggang isang beses lang kada oras ito ginagawa. Itakda ang inyong rehiyon sa Settings; kapag wala, malalakas na bagyo lang para sa Pilipinas ang ipinapakita. Dapat naka-on ang mga abiso. Makikita sa Readiness screen kung kailan ito huling sumuri. Laging sundin ang abiso ng PAGASA, kahit walang alerto sa app.',
  ),
  'faq.syncSetup.q': (
    'How do we set up the Family Sync server?',
    'Paano i-set up ang server ng Family Sync?',
  ),
  'faq.syncSetup.a': (
    'One person runs the ReadyStock server on a laptop at home (the steps are in the app\'s README). The laptop shows its Wi-Fi address, for example 192.168.1.10. On each phone, on the same Wi-Fi, go to Settings, Family Sync, and enter that address with :3000. To test, open http://192.168.1.10:3000/api/health in the phone\'s browser: it should say "ok". The connection is not encrypted, so use it only on your home Wi-Fi.',
    'Patatakbuhin ng isang tao ang ReadyStock server sa laptop sa bahay (nasa README ng app ang mga hakbang). Ipapakita ng laptop ang address nito sa Wi-Fi, halimbawa 192.168.1.10. Sa bawat phone na nasa parehong Wi-Fi, pumunta sa Settings, Family Sync, at ilagay ang address na iyon kasama ang :3000. Para subukan, buksan ang http://192.168.1.10:3000/api/health sa browser ng phone: dapat "ok" ang lalabas. Hindi naka-encrypt ang koneksyon, kaya gamitin lang ito sa Wi-Fi ng inyong bahay.',
  ),
  'faq.syncFailed.q': (
    'Why does Family Sync not connect?',
    'Bakit hindi kumokonekta ang Family Sync?',
  ),
  'faq.syncFailed.a': (
    'The phone and the laptop running the server must be on the same Wi-Fi, and the server must be running. Check the server address in Family Sync (for example 192.168.1.10:3000) and that the laptop firewall allows it. Your changes are kept on the phone and sent once it connects. "Clear Data" in Settings clears this phone only, not the household.',
    'Dapat nasa parehong Wi-Fi ang phone at ang laptop na nagpapatakbo ng server, at dapat tumatakbo ang server. Suriin ang address ng server sa Family Sync (halimbawa 192.168.1.10:3000) at na pinapayagan ito ng firewall ng laptop. Nakatago sa phone ang mga pagbabago mo at ipapadala kapag nakakonekta na. Ang "Burahin ang Data" sa Settings ay para sa phone na ito lang, hindi sa buong sambahayan.',
  ),
  'faq.syncConflict.q': (
    'Why did I get a "stock count conflict" notice?',
    'Bakit may abisong "hindi tugma ang bilang"?',
  ),
  'faq.syncConflict.a': (
    'Two phones used more of an item than the household had, for example both deducted the last bottles while offline. The app shows 0 instead of a negative amount. Count what you really have and edit the item to the right quantity.',
    'Mas marami ang nagamit ng dalawang phone kaysa sa mayroon ang sambahayan, halimbawa pareho silang nagbawas ng huling bote habang offline. 0 ang ipinapakita ng app sa halip na negatibong dami. Bilangin kung ilan talaga ang mayroon kayo at i-edit ang item sa tamang dami.',
  ),
};
