/// The Filipino of every text in the app, by its English. Grouped by the file
/// that shows it first; a text used in several places has one translation.
///
/// Keep every `{placeholder}` (Filipino has no plural "s", so `{s}` can go)
/// and any space at the start or end. `test/l10n_test.dart` fails when a text
/// is missing here. Names, places, what people type and the legal documents
/// stay as they are.
const Map<String, String> filipino = <String, String>{
  // app.dart
  'View': 'Tingnan',
  'Your session has expired. Please log in again.':
      'Nag-expire na ang session mo. Mag-log in ulit.',

  // core/utils/amount_input.dart
  'Enter {what}.': 'Ilagay ang {what}.',
  'Remove the space.': 'Alisin ang espasyo.',
  'Use a dot for decimals, e.g. 2.5.': 'Tuldok ang gamitin sa decimal, hal. 2.5.',
  'Numbers only, e.g. 2 or 2.5.': 'Numero lang, hal. 2 o 2.5.',
  'Whole numbers only.': 'Buong numero lang.',
  'Up to {maxDecimals} decimal place{s}.': 'Hanggang {maxDecimals} decimal lang.',
  'Must be more than 0.': 'Dapat higit sa 0.',
  'Only {max}{unit} available': '{max}{unit} lang ang available',

  // core/utils/formatters.dart
  'Just now': 'Ngayon lang',
  '{n}m ago': '{n} min ang nakalipas',
  '{n}h ago': '{n} oras ang nakalipas',
  '{n}d ago': '{n} araw ang nakalipas',
  '{n}w ago': '{n} linggo ang nakalipas',
  'Today {clock}': 'Ngayon {clock}',
  'Yesterday {clock}': 'Kahapon {clock}',

  // core/utils/media_files.dart
  'Videos must be 10 MB or smaller.': 'Hanggang 10 MB lang ang video.',

  // core/utils/offer_price_check.dart
  'your asking price': 'hinihingi mong presyo',
  'the asking price': 'hinihinging presyo',
  'The seller may decline it.': 'Baka tanggihan ito ng seller.',
  'the market price': 'presyo sa merkado',
  '{label} of PHP {reference} / {unit}': '{label} na PHP {reference} / {unit}',
  'This is {percent}% below {of}.{outcome}': 'Mas mababa ito nang {percent}% sa {of}.{outcome}',
  'This is {percent}% above {of}. Check the amount before sending.':
      'Mas mataas ito nang {percent}% sa {of}. Tingnan muna ang halaga bago ipadala.',

  // core/utils/password_policy.dart
  'Choose a password.': 'Pumili ng password.',
  'Use at most {maxLength} characters.': 'Hanggang {maxLength} character lang.',
  'Your password needs everything ticked below.': 'Kailangang may tsek ang lahat ng nasa ibaba.',

  // app_update/widgets/app_update_dialog.dart
  'Update required': 'Kailangang mag-update',
  'Update available': 'May bagong update',
  'This version of Kubo is no longer supported. Update to {version} to keep using the app.':
      'Hindi na suportado ang bersyong ito ng Kubo. Mag-update sa {version} para patuloy na magamit ang app.',
  'Kubo {version} is ready to install.': 'Handa nang i-install ang Kubo {version}.',
  'Downloading…': 'Dina-download…',
  'Downloading… {percent}%': 'Dina-download… {percent}%',
  'Finish the update in the installer. If you closed it, tap Install.':
      'Tapusin ang update sa installer. Kung naisara mo ito, i-tap ang I-install.',
  'Later': 'Mamaya',
  'Update': 'I-update',
  'Install': 'I-install',

  // app_update/widgets/app_version_tile.dart
  'App Version': 'Bersyon ng App',
  'Checking for updates…': 'Tinitingnan kung may update…',
  'Version {version} · Checking for updates…': 'Bersyon {version} · Tinitingnan kung may update…',
  'Version {version} · Up to date': 'Bersyon {version} · Pinakabago na',
  'Version {version} · Update available: {latest}': 'Bersyon {version} · May update: {latest}',
  'Version {version} · Could not check for updates. Tap to try again.':
      'Bersyon {version} · Hindi matingnan kung may update. I-tap para subukan ulit.',
  'Version {version}': 'Bersyon {version}',

  // chat/providers/chat_controller.dart
  'Log in to view messages.': 'Mag-log in para makita ang mga mensahe.',
  'Log in to send messages.': 'Mag-log in para magpadala ng mensahe.',
  'Log in to make offers.': 'Mag-log in para mag-alok.',

  // chat/providers/messages_controller.dart
  'Log in to see your messages.': 'Mag-log in para makita ang mga mensahe mo.',

  // chat/screens/chat_page.dart
  'Could not delete the chat. {reason}': 'Hindi mabura ang chat. {reason}',
  'Chat deleted': 'Nabura na ang chat',
  'Offer accepted. Order #{orderId} is in progress.':
      'Tinanggap ang alok. Inaasikaso na ang Order #{orderId}.',
  'Order #{id} placed.': 'Naka-order na: Order #{id}.',
  'Chat options': 'Mga opsyon sa chat',
  'Delete chat': 'Burahin ang chat',
  'Retry': 'Subukan ulit',
  'No messages yet. Say hello or make an offer.': 'Wala pang mensahe. Bumati o mag-alok na.',

  // chat/screens/messages_page.dart
  'MESSAGES': 'MGA MENSAHE',

  // chat/widgets/chat_input_bar.dart
  'Send a photo': 'Magpadala ng larawan',
  'Write a message': 'Sumulat ng mensahe',
  'Send': 'Ipadala',
  'Finishing up…': 'Tinatapos na…',
  'Sending {photo}… {percent}%': 'Ipinapadala ang {photo}… {percent}%',
  'video': 'video',
  'photo': 'larawan',

  // chat/widgets/chat_message_bubble.dart
  'Withdrawn': 'Binawi',
  'Replaced': 'Napalitan',
  'Accepted': 'Tinanggap',
  'Declined': 'Tinanggihan',
  'Sending…': 'Ipinapadala…',
  'Hide the time sent': 'Itago ang oras ng pagpapadala',
  'Show the time sent': 'Ipakita ang oras ng pagpapadala',
  'Photo from {senderName}': 'Larawan mula kay {senderName}',
  'view full screen': 'tingnan nang buo',
  'Offer': 'Alok',
  'Counter Offer': 'Counter-Offer',
  'Offer Accepted': 'Tinanggap ang Alok',
  'Offer Declined': 'Tinanggihan ang Alok',
  'Deal Cancelled': 'Kinansela ang Kasunduan',
  'Offer Withdrawn': 'Binawi ang Alok',
  'Total PHP {total}': 'Kabuuan PHP {total}',
  'Reason: {label}': 'Dahilan: {label}',
  'Order Update': 'Update sa Order',
  'View Order': 'Tingnan ang Order',

  // chat/widgets/chat_product_header.dart
  'Opens order #{orderId}': 'Bubuksan ang order #{orderId}',
  'Opens the listing': 'Bubuksan ang listing',
  'Accept this offer?': 'Tanggapin ang alok na ito?',
  '{offeredQuantity} {unit} of {cropName}': '{offeredQuantity} {unit} ng {cropName}',
  'PHP {offeredPrice} / {unit} · total PHP {total}':
      'PHP {offeredPrice} / {unit} · kabuuan PHP {total}',
  'These terms are final once accepted.': 'Hindi na mababago ang mga ito kapag tinanggap.',
  'These terms are final once accepted, and the order starts right away.':
      'Hindi na mababago ang mga ito kapag tinanggap, at magsisimula agad ang order.',
  'Back': 'Bumalik',
  'Accept Offer': 'Tanggapin ang Alok',
  'counter-offer': 'counter-offer',
  'offer': 'alok',
  'This closes the negotiation. You can make a new offer afterwards.':
      'Matatapos nito ang tawaran. Puwede kang mag-alok ulit pagkatapos.',
  'The previous offer of PHP {price} × {quantity} {unit} goes back on the table, and the history stays in the chat.':
      'Babalik ang naunang alok na PHP {price} × {quantity} {unit}, at mananatili sa chat ang mga napag-usapan.',
  'This is your last withdrawal on this listing.':
      'Ito na ang huling beses na puwede kang bumawi sa listing na ito.',
  'You can withdraw {left} more {times} on this listing after this.':
      'Puwede ka pang bumawi nang {left} {times} sa listing na ito pagkatapos nito.',
  'time': 'beses',
  'times': 'beses',
  'Withdraw your {what}?': 'Bawiin ang {what} mo?',
  'Keep It': 'Huwag Bawiin',
  'Withdraw {what}': 'Bawiin ang {what}',
  'Counter': 'Counter',
  'Cancel this deal?': 'Kanselahin ang kasunduan?',
  'The {quantity} set aside for it goes back on the listing, and {userId} will be told the deal is off.':
      'Babalik sa listing ang {quantity} na nakalaan dito, at sasabihan si {userId} na hindi na tuloy ang kasunduan.',
  'Keep Deal': 'Ituloy ang Kasunduan',
  'Cancel Deal': 'Kanselahin ang Kasunduan',
  '{what} on the table': '{what} na pinag-uusapan',
  'Accept': 'Tanggapin',
  'Counter / Edit': 'Counter / Baguhin',
  'Decline': 'Tanggihan',
  'Waiting for {waitingOn}': 'Hinihintay si {waitingOn}',
  'No withdrawals left on this listing': 'Hindi ka na puwedeng bumawi sa listing na ito',
  'Withdraw': 'Bawiin',
  'in progress': 'inaasikaso',
  'ready for pickup': 'handa nang kunin',
  'out for delivery': 'inihahatid na',
  'received': 'natanggap na',
  'cancelled': 'kinansela',
  'Order #{orderId} {statusLabel}': 'Order #{orderId} {statusLabel}',
  'Rate': 'Mag-rate',
  'Offer accepted · {termsLabel}': 'Tinanggap ang alok · {termsLabel}',
  'Offer accepted · waiting for {buyerName} to arrange pickup or delivery':
      'Tinanggap ang alok · hinihintay si {buyerName} na ayusin ang pickup o delivery',
  'Arrange Pickup': 'Ayusin ang Pickup',
  'Last Deal Cancelled': 'Kinansela ang Huling Kasunduan',
  'Last Offer Declined': 'Tinanggihan ang Huling Alok',
  'Last offer declined: {label}': 'Tinanggihan ang huling alok: {label}',
  'Make New Offer': 'Mag-alok Ulit',
  'Make Offer': 'Mag-alok',
  'No offer yet.': 'Wala pang alok.',
  'This listing is no longer available.': 'Hindi na available ang listing na ito.',

  // chat/widgets/counter_offer_dialog.dart
  'a price per {unit}': 'presyo kada {unit}',
  'a quantity': 'dami',
  'Change the price, quantity or handover, or accept the offer instead.':
      'Baguhin ang presyo, dami o paraan ng pag-abot, o tanggapin na lang ang alok.',
  'Counter on {cropName}': 'Counter sa {cropName}',
  'On the table: {current}': 'Pinag-uusapan: {current}',
  'Your counter replaces this offer.': 'Papalitan ng counter mo ang alok na ito.',
  'Price per {unit}': 'Presyo kada {unit}',
  'Quantity': 'Dami',
  'Farther than you usually go. You can raise the price per unit to cover the extra transport.':
      'Mas malayo ito sa karaniwan mong pinupuntahan. Puwede mong taasan ang presyo kada unit para sa dagdag na gastos sa biyahe.',
  'Cancel': 'Kanselahin',
  'Send Counter': 'Ipadala ang Counter',
  'Decline this offer?': 'Tanggihan ang alok na ito?',
  'Pick a reason. The buyer sees it in the chat, so they know what to change.':
      'Pumili ng dahilan. Makikita ito ng buyer sa chat para alam niya kung ano ang babaguhin.',
  'Keep Offer': 'Huwag Tanggihan',

  // chat/widgets/delete_conversation_dialog.dart
  'The other person': 'Ang kausap mo',
  'Delete this chat?': 'Burahin ang chat na ito?',
  'The chat and its messages will be removed from your inbox. {name} will still see them, and if either of you sends a new message, the chat comes back with just the new messages.':
      'Aalisin sa inbox mo ang chat at ang mga mensahe nito. Makikita pa rin ito ni {name}, at kapag may nagpadala ng bagong mensahe sa inyo, babalik ang chat pero mga bagong mensahe lang ang laman.',
  'Delete': 'Burahin',

  // chat/widgets/messages_view.dart
  'No conversations yet. Make an offer or message a seller from a listing to start one.':
      'Wala ka pang kausap. Mag-alok o mag-message sa seller mula sa isang listing para magsimula.',
  'now': 'ngayon',
  'Unread conversation with {name}': 'Hindi pa nababasang usapan kay {name}',
  'Conversation with {name}': 'Usapan kay {name}',
  'Refresh': 'I-refresh',

  // deals/screens/deal_celebration_page.dart
  'You just closed a deal!': 'May natapos kang kasunduan!',
  '{name} received the produce.': 'Natanggap na ni {name} ang produkto.',
  'You received your order from {name}.': 'Natanggap mo na ang order mo mula kay {name}.',
  'How was dealing with {name}? Your review helps other growers.':
      'Kumusta katransaksyon si {name}? Makakatulong ang review mo sa ibang magsasaka.',
  'How was the produce? Your review helps other buyers, and photos of the quality and packaging help most.':
      'Kumusta ang produkto? Makakatulong ang review mo sa ibang buyer, lalo na ang mga larawan ng kalidad at pagkakabalot.',
  'Thanks for trading on Kubo.': 'Salamat sa pakikipagkalakalan sa Kubo.',
  'Close': 'Isara',
  'A bear taking a thankful bow': 'Isang oso na yumuyuko bilang pasasalamat',
  'A cartoon cow cheering "Congrats"': 'Isang cartoon na baka na nagsasabing "Congrats"',
  'Congratulations!': 'Maligayang bati!',
  'Deal Amount': 'Halaga ng Kasunduan',
  'Your Total': 'Kabuuan Mo',
  'Write a Review': 'Sumulat ng Review',
  'Done': 'Tapos na',
  'See Lifetime Earnings': 'Tingnan ang Lahat ng Kinita',
  'Maybe Later': 'Mamaya Na',

  // earnings/screens/lifetime_earnings_page.dart
  'Log in to see your earnings.': 'Mag-log in para makita ang kinita mo.',
  'create a listing': 'gumawa ng listing',
  'Lifetime Earnings': 'Kabuuang Kinita',
  'Create a Listing': 'Gumawa ng Listing',
  'Could not load your earnings.': 'Hindi ma-load ang kinita mo.',
  'from {completedOrders} completed order{s}{since}':
      'mula sa {completedOrders} natapos na order{since}',
  ' since {since}': ' simula {since}',
  'This is an estimate from orders buyers marked as received on Kubo. Deals still in progress are not counted until then. It is not valid for tax, invoicing, or financial reporting.':
      'Tantiya ito mula sa mga order na minarkahan ng buyer na natanggap na sa Kubo. Hindi pa kasama ang mga kasunduang inaasikaso pa. Hindi ito magagamit para sa buwis, resibo o pormal na ulat sa pera.',
  'Visible to you only.': 'Ikaw lang ang nakakakita nito.',
  'Your Top Earning Listings': 'Mga Listing na Pinakamalaki ang Kita',
  'Your first sale will show up here once a buyer receives their order.':
      'Lalabas dito ang una mong benta kapag natanggap na ng buyer ang order niya.',
  '{total} on the way': '{total} ang paparating',
  '{deals} deal{s} in progress: accepted offers and orders not yet received.':
      '{deals} kasunduang inaasikaso: mga tinanggap na alok at order na hindi pa natatanggap.',
  '{quantitySold} {unit} sold · {orders} order{s}':
      '{quantitySold} {unit} nabenta · {orders} order',

  // explore/models/location_result.dart
  'Selected location': 'Napiling lokasyon',

  // explore/screens/explore_page.dart
  'Could not reach the Kubo server. Pull down to try again.':
      'Hindi maabot ang Kubo server. Hilahin pababa para subukan ulit.',
  'Could not refresh. Check your connection and try again.':
      'Hindi ma-refresh. Tingnan ang koneksyon mo at subukan ulit.',
  'Menu': 'Menu',
  'Notifications': 'Mga Notification',
  'Saved listings': 'Mga na-save na listing',
  'Messages': 'Mga Mensahe',
  'List View': 'Listahan',
  'Map View': 'Mapa',
  'Within {amount} km of {label}': 'Sa loob ng {amount} km mula sa {label}',
  'Could not load more listings. Tap to retry':
      'Hindi ma-load ang iba pang listing. I-tap para subukan ulit',
  'Could not load listings': 'Hindi ma-load ang mga listing',
  'Try Again': 'Subukan Ulit',
  'Nothing here yet': 'Wala pang laman dito',
  'No listings within {amount} km of {label}.':
      'Walang listing sa loob ng {amount} km mula sa {label}.',
  'No listings available for this region yet.': 'Wala pang listing sa rehiyong ito.',
  'Show All Listings': 'Ipakita ang Lahat ng Listing',
  'No listings yet': 'Wala pang listing',
  'Fresh harvests from local growers will show up here.':
      'Lalabas dito ang mga bagong ani mula sa mga lokal na magsasaka.',
  'Explore Menu': 'Explore Menu',
  'Market': 'Merkado',
  'Saved': 'Na-save',
  'Help and Guide': 'Tulong at Gabay',
  'Language': 'Wika',
  'Report': 'Mag-report',
  'Log Out': 'Mag-log Out',

  // explore/services/location_search_service.dart
  'Location search failed ({statusCode})':
      'Hindi nagtagumpay ang paghahanap ng lokasyon ({statusCode})',

  // explore/widgets/drawer_list_tile.dart
  'Coming Soon': 'Malapit Na',

  // explore/widgets/explore_bottom_nav.dart
  'Home': 'Home',
  'Search': 'Maghanap',
  'Search tools and filters will be added here next.':
      'Susunod na idadagdag dito ang mga pang-search at filter.',
  'Create Listing': 'Gumawa ng Listing',
  'The listing creation flow will live here.': 'Dito ilalagay ang paggawa ng listing.',
  'Insights': 'Insights',
  'Performance and activity insights will appear here.':
      'Lalabas dito ang mga datos tungkol sa performance at aktibidad.',
  'Profile': 'Profile',
  'Profile settings and account details will appear here.':
      'Lalabas dito ang settings ng profile at detalye ng account.',

  // explore/widgets/explore_listing_card.dart
  '{title} saved': 'Na-save ang {title}',

  // explore/widgets/listings_map.dart
  '{count} listing{s}': '{count} listing',
  '{listingsLabel} from {sellers} sellers': '{listingsLabel} mula sa {sellers} seller',
  ' in {regionLabel}': ' sa {regionLabel}',
  'produce': 'produkto',
  'bagsakan centers': 'bagsakan center',
  'No {what} within {amount} km of {label}. Try a wider radius.':
      'Walang {what} sa loob ng {amount} km mula sa {label}. Lakihan ang radius.',
  'No listings{regionSuffix} to show on the map yet.':
      'Wala pang listing{regionSuffix} na maipapakita sa mapa.',
  'These listings are not on the map yet. Pull down to refresh in a moment.':
      'Wala pa sa mapa ang mga listing na ito. Hilahin pababa para mag-refresh maya-maya.',
  'No bagsakan centers{regionSuffix} yet.': 'Wala pang bagsakan center{regionSuffix}.',
  'OpenStreetMap contributors': 'Mga contributor ng OpenStreetMap',
  'Show produce listings': 'Ipakita ang mga listing ng produkto',
  'Show bagsakan centers': 'Ipakita ang mga bagsakan center',
  'Show all pins': 'Ipakita ang lahat ng pin',
  'Show the whole country': 'Ipakita ang buong bansa',
  'Expand map': 'Palakihin ang mapa',
  'Minimize map': 'Paliitin ang mapa',
  '{centers} bagsakan center{s}{regionSuffix}': '{centers} bagsakan center{regionSuffix}',
  '{plotted} of {listings} listings mapped, {missing} not on the map yet':
      '{plotted} sa {listings} listing ang nasa mapa, {missing} ang wala pa',
  '{plotted} listing{s} in {pins} location{s2}': '{plotted} listing sa {pins} lokasyon',
  '{listingCount} listing{s} here': '{listingCount} listing dito',

  // explore/widgets/location_filter_sheet.dart
  'No places found for "{query}".': 'Walang nahanap na lugar para sa "{query}".',
  'Could not search locations. Check your connection.':
      'Hindi makapaghanap ng lokasyon. Tingnan ang koneksyon mo.',
  'Location services are turned off. Enable them in system settings, then try again.':
      'Naka-off ang location services. I-on ito sa settings ng telepono, saka subukan ulit.',
  'Location permission was denied. Allow it to use your position, or search for a place instead.':
      'Hindi pinayagan ang lokasyon. Payagan ito para magamit ang kinaroroonan mo, o maghanap na lang ng lugar.',
  'Location permission is permanently denied. Enable it for Kubo in system settings, or search for a place instead.':
      'Permanenteng hindi pinayagan ang lokasyon. Payagan ito para sa Kubo sa settings ng telepono, o maghanap na lang ng lugar.',
  'No GPS fix yet. Move somewhere with a clearer signal, or search for a place instead. (On an emulator, set a location first.)':
      'Wala pang GPS signal. Lumipat sa lugar na mas malinaw ang signal, o maghanap na lang ng lugar. (Sa emulator, magtakda muna ng lokasyon.)',
  'My Location': 'Lokasyon Ko',
  'Could not get your location. Search for a place instead.':
      'Hindi makuha ang lokasyon mo. Maghanap na lang ng lugar.',
  'Search Location': 'Maghanap ng Lokasyon',
  'City, municipality, or barangay': 'Lungsod, munisipalidad, o barangay',
  'Radius': 'Radius',
  'Kilometres (1 - 400)': 'Kilometro (1 - 400)',
  'Use My Current Location': 'Gamitin ang Kinaroroonan Ko',
  'Results': 'Mga Resulta',
  'Recent Locations': 'Mga Kamakailang Lokasyon',
  'Pick a Location to Apply': 'Pumili ng Lokasyong Ilalapat',
  'Apply - {amount} km of {label}': 'Ilapat - {amount} km mula sa {label}',

  // explore/widgets/map_result_cards.dart
  'No listings to show for this filter yet.': 'Wala pang listing para sa filter na ito.',
  'No bagsakan centers to show for this filter yet.':
      'Wala pang bagsakan center para sa filter na ito.',

  // guide/screens/guide_page.dart
  'Skip': 'Laktawan',
  'From first photo to last kilo.': 'Mula unang larawan hanggang huling kilo.',
  'How to use Kubo, in {count} short lessons for sellers and buyers. Go in order, or jump to the one you need.':
      'Paano gamitin ang Kubo, sa {count} maikling aralin para sa mga seller at buyer. Sundan nang sunod-sunod, o pumunta sa kailangan mo.',
  'The pictures show sample people, listings and prices. Maps © OpenStreetMap contributors.':
      'Halimbawa lang ang mga tao, listing at presyo sa mga larawan. Mga mapa © OpenStreetMap contributors.',
  '{group}, lesson {number} of {count}': '{group}, aralin {number} ng {count}',
  'Previous lesson': 'Nakaraang aralin',
  'Next Lesson': 'Susunod na Aralin',
  'Start Using Kubo': 'Simulan ang Kubo',

  // legal/screens/legal_document_page.dart
  'Terms of Service': 'Terms of Service',
  'Privacy Policy': 'Privacy Policy',
  'Deleting your account': 'Pagbura ng account mo',
  'Try again': 'Subukan ulit',

  // legal/screens/legal_update_page.dart
  'Tick the box to continue, or log out.':
      'Lagyan ng tsek ang kahon para magpatuloy, o mag-log out.',
  'Our Terms and Privacy Policy': 'Ang Aming Terms at Privacy Policy',
  'Before you continue, please read and accept Kubo\'s Terms of Service and Privacy Policy. They explain the rules for buying and selling on Kubo, what information we collect, who can see it, and the rights you have over it.':
      'Bago magpatuloy, basahin at tanggapin ang Terms of Service at Privacy Policy ng Kubo. Ipinapaliwanag dito ang mga patakaran sa pagbili at pagbenta sa Kubo, anong impormasyon ang kinokolekta namin, sino ang nakakakita nito, at ang mga karapatan mo rito.',
  'Accept and Continue': 'Tanggapin at Magpatuloy',
  'Finish Orders in Progress': 'Tapusin ang mga Inaasikasong Order',
  'Delete My Account Instead': 'Burahin na Lang ang Account Ko',
  'Orders in Progress': 'Mga Inaasikasong Order',
  'You have no orders in progress.': 'Wala kang inaasikasong order.',

  // legal/services/legal_service.dart
  'The Terms or Privacy Policy were just updated. Please read them again, then tick the box to accept.':
      'Kaka-update lang ng Terms o Privacy Policy. Basahin ulit, saka lagyan ng tsek ang kahon para tanggapin.',

  // legal/widgets/legal_agreement.dart
  'I am 18 or older and I agree to the ': 'Ako ay 18 taong gulang pataas at sumasang-ayon ako sa ',
  ' and the ': ' at sa ',
  ', including how Kubo uses my information.': ', kasama ang paggamit ng Kubo sa impormasyon ko.',
  'Create your Kubo account': 'Gumawa ng Kubo account',
  'There is no Kubo account for this Google account yet. Kubo will use your Google name and email to create one.':
      'Wala pang Kubo account para sa Google account na ito. Gagamitin ng Kubo ang pangalan at email mo sa Google para gumawa nito.',
  'Create Account': 'Gumawa ng Account',

  // listing/models/listing_draft.dart
  'Please add at least one photo.': 'Magdagdag ng kahit isang larawan.',
  'Please choose a category.': 'Pumili ng kategorya.',
  'Please enter a listing title.': 'Ilagay ang pamagat ng listing.',
  'Please enter a price.': 'Ilagay ang presyo.',
  'Enter a price above zero.': 'Dapat higit sa zero ang presyo.',
  'Please enter how much you have to sell.': 'Ilagay kung gaano karami ang ibebenta mo.',
  'Enter a quantity above zero.': 'Dapat higit sa zero ang dami.',
  'Please pick the expected harvest date.': 'Piliin ang inaasahang petsa ng ani.',
  'Please choose a deal method': 'Pumili ng paraan ng pag-abot',

  // listing/screens/create_listing_page.dart
  'Can\'t undo while listings are posting.': 'Hindi maibabalik habang nagpo-post ng mga listing.',
  'Listing {index} cleared': 'Na-clear ang Listing {index}',
  'Listing {index} deleted': 'Nabura ang Listing {index}',
  'Discard this listing?': 'Itapon ang listing na ito?',
  'Discard {unsaved} drafts?': 'Itapon ang {unsaved} draft?',
  'What you entered has not been posted yet.': 'Hindi pa naka-post ang inilagay mo.',
  'Discard': 'Itapon',
  'A listing can have up to {maxListingPhotos} photos.':
      'Hanggang {maxListingPhotos} larawan lang ang puwede sa isang listing.',
  'Choose from Gallery': 'Pumili sa Gallery',
  'Up to {remaining} more': 'Hanggang {remaining} pa',
  'Take a Photo': 'Kumuha ng Larawan',
  'Could not open your photos.': 'Hindi mabuksan ang mga larawan mo.',
  'Only the first {accepted} photos were added. A listing can have up to {maxListingPhotos}.':
      'Ang unang {accepted} larawan lang ang naidagdag. Hanggang {maxListingPhotos} lang ang puwede sa isang listing.',
  'Make Cover Photo': 'Gawing Cover Photo',
  'Buyers see this one first': 'Ito ang unang makikita ng mga buyer',
  'Remove Photo': 'Alisin ang Larawan',
  'Photo removed': 'Inalis ang larawan',
  'The photo was not put back: a listing can have up to {maxListingPhotos} photos.':
      'Hindi naibalik ang larawan: hanggang {maxListingPhotos} larawan lang ang puwede sa isang listing.',
  'Expected Harvest Date': 'Inaasahang Petsa ng Ani',
  'Harvest Date': 'Petsa ng Ani',
  'Uploading photos...': 'Ina-upload ang mga larawan...',
  'Some photos could not be uploaded. Please use JPG, PNG, or WebP photos.':
      'May mga larawang hindi na-upload. Gumamit ng larawang JPG, PNG, o WebP.',
  'Saving...': 'Sine-save...',
  'Posting...': 'Pino-post...',
  'Please log in before {creating} a listing.': 'Mag-log in muna bago {creating} ng listing.',
  'editing': 'mag-edit',
  'creating': 'gumawa',
  'Please complete the details marked in red.': 'Kumpletuhin ang mga detalyeng may markang pula.',
  '"{title}" is now listed.': 'Naka-list na ang "{title}".',
  '"{title}" is listed. {drafts} draft{s} left.':
      'Naka-list na ang "{title}". {drafts} draft pa ang natitira.',
  'Listing {first} needs a few more details.':
      'May ilan pang kulang na detalye sa Listing {first}.',
  '{invalid} listings need a few more details.':
      'May ilan pang kulang na detalye sa {invalid} listing.',
  'Posted {posted} listing{s}.': 'Na-post ang {posted} listing.',
  '{postedLabel} {restored} draft{s} left.': '{postedLabel} {restored} draft pa ang natitira.',
  'Posted {posted} of {total}. {error}': 'Na-post ang {posted} sa {total}. {error}',
  'EDIT LISTING': 'I-EDIT ANG LISTING',
  'SELL YOUR PRODUCE': 'IBENTA ANG ANI MO',
  'Post all ({drafts})': 'I-post lahat ({drafts})',
  'Update your produce': 'I-update ang produkto mo',
  'Listing {index}': 'Listing {index}',
  'Clear Details': 'I-clear ang mga Detalye',
  'Delete this draft': 'Burahin ang draft na ito',
  'Add clear photos of your harvest. The first one is the cover.':
      'Magdagdag ng malinaw na larawan ng ani mo. Ang una ang magiging cover.',
  'Tap to edit photos. Long-press and drag to reorder. {photos}/{maxListingPhotos}':
      'I-tap para i-edit ang larawan. Pindutin nang matagal at hilahin para pagpalit-palitin. {photos}/{maxListingPhotos}',
  'Category': 'Kategorya',
  'Select a category': 'Pumili ng kategorya',
  'Listing Title': 'Pamagat ng Listing',
  'e.g. Lakatan bananas, Baguio strawberries': 'hal. Saging na lakatan, strawberry ng Baguio',
  'Quality': 'Kalidad',
  'Select quality': 'Pumili ng kalidad',
  'Farming Method': 'Paraan ng Pagsasaka',
  'Select farming method': 'Pumili ng paraan ng pagsasaka',
  'Description': 'Paglalarawan',
  'Choose a template': 'Pumili ng template',
  'Variety, size, taste, how it was stored, and anything buyers should know.':
      'Uri, laki, lasa, paano itinago, at anumang dapat malaman ng buyer.',
  'Price': 'Presyo',
  'Price of your listing': 'Presyo ng listing mo',
  'Unit': 'Unit',
  'per {unit}': 'kada {unit}',
  'Sold per': 'Ibinebenta kada',
  'Available Quantity': 'Available na Dami',
  'How much you have to sell': 'Gaano karami ang ibebenta mo',
  'Pre-order': 'Pre-order',
  'List now, ship to the buyer once it is harvested':
      'I-list na ngayon, ipadala sa buyer kapag naani na',
  'When will it be ready?': 'Kailan ito magiging handa?',
  'When was it picked?': 'Kailan ito inani?',
  'Clear date': 'Alisin ang petsa',
  'Deal Method': 'Paraan ng Pag-abot',
  'Meet-up': 'Meet-up',
  'Drop it off at a bagsakan center for the buyer to pick up':
      'Dalhin ito sa bagsakan center para kunin ng buyer',
  'Delivery': 'Delivery',
  'You book a courier and share the tracking number':
      'Ikaw ang magbu-book ng courier at magbibigay ng tracking number',
  'Save Changes': 'I-save ang mga Pagbabago',
  'List It!': 'I-post na!',
  'Market avg for {name}: PHP {price}/{unit} nationwide{source}':
      'Average sa merkado ng {name}: PHP {price}/{unit} sa buong bansa{source}',
  'Use': 'Gamitin',

  // listing/screens/listing_page.dart
  'Marked as sold out. Buyers can no longer make offers.':
      'Minarkahang sold out. Hindi na makakapag-alok ang mga buyer.',
  'Listing updated.': 'Na-update ang listing.',
  'Withdraw Offer': 'Bawiin ang Alok',
  'View Offer': 'Tingnan ang Alok',
  'View Counter': 'Tingnan ang Counter',
  'Offer withdrawn.': 'Binawi na ang alok.',
  'Log in to message the seller.': 'Mag-log in para mag-message sa seller.',
  'This listing cannot be messaged.': 'Hindi puwedeng mag-message sa listing na ito.',
  'Share': 'I-share',
  'Report This Listing': 'I-report ang Listing na Ito',
  ' in {locationLabel}': ' sa {locationLabel}',
  '{title}, {price}{where}.\n\nSee it on Kubo: {link}': '{title}, {price}{where}.\n\nTingnan sa Kubo: {link}',
  'Could not make a share link. {reason}': 'Hindi makagawa ng share link. {reason}',
  '{title} on Kubo': '{title} sa Kubo',
  'Sold Out': 'Sold Out',
  'you': 'mo',
  '{availableQuantity} {unit} available': '{availableQuantity} {unit} available',
  'Expected harvest {harvestDate}': 'Inaasahang ani {harvestDate}',
  'Harvested {harvestDate}': 'Inani noong {harvestDate}',
  'like': 'like',
  'likes': 'like',
  'About This Listing': 'Tungkol sa Listing na Ito',
  'Pick it up at a bagsakan center': 'Kunin sa bagsakan center',
  'The farmer ships it by courier': 'Ipapadala ng magsasaka sa courier',
  'Manage Listing': 'I-manage ang Listing',
  'Sold': 'Nabenta',
  'Message': 'Mag-message',
  'Remove from saved': 'Alisin sa mga na-save',
  'Save listing': 'I-save ang listing',

  // listing/widgets/expandable_description.dart
  'Show less': 'Paikliin',
  'Read more': 'Magbasa pa',

  // listing/widgets/fulfillment_picker.dart
  'How will it change hands?': 'Paano ito iaabot?',
  'Pickup': 'Pickup',
  'Courier Delivery': 'Courier Delivery',
  'No bagsakan centers are set up yet. Choose courier delivery instead.':
      'Wala pang bagsakan center. Piliin na lang ang courier delivery.',
  'Showing the centers this seller drops off at.':
      'Ipinapakita ang mga center na pinagdadalhan ng seller na ito.',
  'Not serviceable in seller\'s area': 'Hindi abot sa lugar ng seller',
  'Outside your usual centers': 'Wala sa karaniwan mong mga center',
  'Pickup from {originLabel}': 'Pickup mula sa {originLabel}',
  'Not one you usually book': 'Hindi mo karaniwang bino-book',
  'Please select a pickup or delivery option.': 'Pumili ng pickup o delivery.',
  'Please select a bagsakan center for pickup.': 'Pumili ng bagsakan center para sa pickup.',
  'Please select a courier.': 'Pumili ng courier.',

  // listing/widgets/listing_draft_strip.dart
  'Listing {number}': 'Listing {number}',
  'Add': 'Dagdag',

  // listing/widgets/listing_form_fields.dart
  '{text} (Optional)': '{text} (Opsyonal)',

  // listing/widgets/listing_image_carousel.dart
  'Photo {i} of {images}': 'Larawan {i} ng {images}',
  'Listing photo': 'Larawan ng listing',

  // listing/widgets/listing_photo_row.dart
  'Cover': 'Cover',
  'Add Photos': 'Magdagdag ng Larawan',

  // listing/widgets/make_offer_dialog.dart
  'Log in to make an offer.': 'Mag-log in para mag-alok.',
  'This listing is sold out.': 'Sold out na ang listing na ito.',
  'This listing cannot receive offers.': 'Hindi puwedeng alukan ang listing na ito.',
  'This is your own listing.': 'Sarili mong listing ito.',
  'make an offer': 'mag-alok',
  'unit': 'unit',
  'your price per {unit}': 'presyo mo kada {unit}',
  '{sellerLabel} listed {title} for {asking}':
      'Ini-list ni {sellerLabel} ang {title} sa halagang {asking}',
  'Your price per {unit}': 'Presyo mo kada {unit}',
  'Enter your offer': 'Ilagay ang alok mo',
  'Quantity ({availableQuantity} {unit} available)': 'Dami ({availableQuantity} {unit} available)',
  'How much': 'Gaano karami',
  'Could not load the seller\'s pickup and delivery options. {reachError}':
      'Hindi ma-load ang mga opsyon ng seller sa pickup at delivery. {reachError}',

  // listing/widgets/manage_listing_sheet.dart
  'Remove this listing?': 'Alisin ang listing na ito?',
  '"{title}" will disappear from Kubo for buyers and from your profile. Offers already made on it are kept.':
      'Mawawala sa Kubo ang "{title}" para sa mga buyer at sa profile mo. Mananatili ang mga alok na naibigay na rito.',
  'Remove': 'Alisin',
  'Edit Listing': 'I-edit ang Listing',
  'Pickup & Delivery': 'Pickup at Delivery',
  'Optional: centers and couriers for this listing only':
      'Opsyonal: mga center at courier para sa listing na ito lang',
  'Mark as Available': 'Markahang Available',
  'Mark as Sold Out': 'Markahang Sold Out',
  'Buyers can find it and make offers again.':
      'Mahahanap ito ng mga buyer at makakapag-alok ulit sila.',
  'Stays on your profile; buyers can no longer offer on it.':
      'Mananatili sa profile mo; hindi na makakapag-alok dito ang mga buyer.',
  'Remove Listing': 'Alisin ang Listing',

  // listing/widgets/market_reference_line.dart
  '{amount}% above market': '{amount}% mas mataas sa merkado',
  '{amount}% below market': '{amount}% mas mababa sa merkado',
  'At Market Price': 'Kapresyo ng Merkado',
  'Market avg PHP {price}/{unit} {scopeLabel} · {name}{source}':
      'Average sa merkado PHP {price}/{unit} {scopeLabel} · {name}{source}',

  // listing/widgets/seller_card.dart
  'Sold By': 'Ibinebenta ni',
  'Verified Local Grower': 'Beripikadong Lokal na Magsasaka',
  'View Profile': 'Tingnan ang Profile',
  'Seller rating': 'Rating ng seller',
  'No seller reviews yet': 'Wala pang review ang seller',
  'Seller rated {amount} from {sellerReviewCount} reviews':
      '{amount} ang rating ng seller mula sa {sellerReviewCount} review',
  'Rating for {title}': 'Rating para sa {title}',
  'No {title} reviews yet': 'Wala pang review ang {title}',
  '{title} rated {amount} from {produceReviewCount} reviews':
      '{amount} ang rating ng {title} mula sa {produceReviewCount} review',

  // listing/widgets/similar_listings_section.dart
  'Similar Produce': 'Mga Katulad na Produkto',
  'See all': 'Tingnan lahat',

  // login/screens/create_account_page.dart
  'First time here?\nWe\'ll help you get started':
      'Unang beses mo rito?\nTutulungan ka naming magsimula',
  'Already have an account?': 'May account ka na?',
  'Back to Login': 'Bumalik sa Login',

  // login/screens/email_login_page.dart
  'Enter your email and password': 'Ilagay ang email at password mo',
  'Continue with Email': 'Magpatuloy gamit ang Email',
  'Welcome back': 'Maligayang pagbabalik',
  'Sign in with the email and password on your Kubo account.':
      'Mag-sign in gamit ang email at password ng Kubo account mo.',
  'Email': 'Email',
  'Password': 'Password',
  'Forgot password?': 'Nakalimutan ang password?',
  'Log in': 'Mag-log in',

  // login/screens/forgot_password_page.dart
  'Enter the 6-digit code from the email.': 'Ilagay ang 6 na numerong code mula sa email.',
  'Type the new password again.': 'I-type ulit ang bagong password.',
  'Does not match the new password.': 'Hindi tugma sa bagong password.',
  'Enter the email of your Kubo account': 'Ilagay ang email ng Kubo account mo',
  'A new code is on its way. The old one no longer works.':
      'Papunta na ang bagong code. Hindi na gagana ang luma.',
  'Password updated successfully.': 'Na-update na ang password.',
  'Forgot Password': 'Nakalimutan ang Password',
  'Enter the email of your Kubo account. We will send you a code to set a new password.':
      'Ilagay ang email ng Kubo account mo. Magpapadala kami ng code para makagawa ka ng bagong password.',
  'Send Code': 'Ipadala ang Code',
  'Verify Your Email': 'Kumpirmahin ang Email Mo',
  'We sent a 6-digit code to {email}. It can take a minute to arrive. The code works for 15 minutes.':
      'Nagpadala kami ng code na 6 na numero sa {email}. Puwede itong abutin ng isang minuto. Gagana ang code sa loob ng 15 minuto.',
  'No email yet? Check your Spam folder too.': 'Wala pang email? Tingnan din ang Spam folder mo.',
  'If {email} has a Kubo account, a 6-digit code is on its way. Check your Spam folder too. The code works for 15 minutes.':
      'Kung may Kubo account ang {email}, may paparating na code na 6 na numero. Tingnan din ang Spam folder mo. Gagana ang code sa loob ng 15 minuto.',
  '6-Digit Code': 'Code na 6 na Numero',
  'Verify Code': 'I-verify ang Code',
  'Code verified. Create a new password for {email}.':
      'Na-verify na ang code. Gumawa ng bagong password para sa {email}.',
  'New Password': 'Bagong Password',
  'Confirm New Password': 'Kumpirmahin ang Bagong Password',
  'Set New Password': 'Itakda ang Bagong Password',
  'Send a New Code': 'Magpadala ng Bagong Code',
  'Use a Different Email': 'Gumamit ng Ibang Email',

  // login/screens/get_started_page.dart
  'Type your password again.': 'I-type ulit ang password mo.',
  'The passwords do not match.': 'Hindi magkatugma ang mga password.',
  'Please complete all account and address fields':
      'Kumpletuhin ang lahat ng detalye ng account at address',
  'Let\'s get you started': 'Magsimula na tayo',
  'I just wanna know you better, know you better, know you better now':
      'Gusto ka lang naming mas makilala',
  'First Name': 'Pangalan',
  'Write your first name here': 'Isulat dito ang pangalan mo',
  'Last Name': 'Apelyido',
  'Write your last name here': 'Isulat dito ang apelyido mo',
  'Choose a password': 'Pumili ng password',
  'Confirm Password': 'Kumpirmahin ang Password',
  'Type the same password again': 'I-type ulit ang parehong password',
  'Contact Number': 'Contact Number',
  'Region': 'Rehiyon',
  'Select your region': 'Piliin ang rehiyon mo',
  'Province': 'Probinsya',
  'Select a region first': 'Pumili muna ng rehiyon',
  'Select your province': 'Piliin ang probinsya mo',
  'City': 'Lungsod',
  'Select a province first': 'Pumili muna ng probinsya',
  'Select your city': 'Piliin ang lungsod mo',
  'ZIP Code': 'ZIP Code',
  'e.g. 1000': 'hal. 1000',
  'Please agree to the Terms of Service and Privacy Policy to create an account.':
      'Sumang-ayon sa Terms of Service at Privacy Policy para makagawa ng account.',

  // login/screens/login_page.dart
  'Skip the grocery store lines and get fresh, farm-certified goods delivered straight from local fields to your family\'s table':
      'Iwasan ang pila sa grocery at kumuha ng sariwang produkto mula mismo sa mga lokal na bukid papunta sa hapag ng pamilya mo',
  'Continue with Google': 'Magpatuloy gamit ang Google',

  // login/services/auth_service.dart
  'contact number': 'contact number',
  'address': 'address',

  // login/services/google_auth.dart
  'Google sign-in is not available on this device.':
      'Hindi available ang Google sign-in sa device na ito.',
  'Google sign-in is not set up in this version of the app.':
      'Hindi naka-set up ang Google sign-in sa bersyong ito ng app.',
  'Google did not confirm your account. Please try again.':
      'Hindi kinumpirma ng Google ang account mo. Subukan ulit.',
  'Google sign-in was interrupted. Please try again.': 'Naputol ang Google sign-in. Subukan ulit.',
  'Google sign-in needs an up-to-date Google Play services. Update it from the Play Store, then try again.':
      'Kailangan ng Google sign-in ang updated na Google Play services. I-update ito sa Play Store, saka subukan ulit.',
  'Google sign-in is not set up correctly in this version of the app.':
      'Mali ang pagkaka-set up ng Google sign-in sa bersyong ito ng app.',
  'Could not open Google sign-in. Please try again.':
      'Hindi mabuksan ang Google sign-in. Subukan ulit.',
  'There is no Google account on this device. Add one in your phone\'s Settings, then try again.':
      'Walang Google account sa device na ito. Magdagdag sa Settings ng telepono mo, saka subukan ulit.',
  'Google sign-in failed. Check your connection and try again.':
      'Hindi nagtagumpay ang Google sign-in. Tingnan ang koneksyon mo at subukan ulit.',

  // login/widgets/kubo_hero_image.dart
  'Add the Kubo illustration to\nassets/images/bahay-kubo.webp':
      'Idagdag ang larawan ng Kubo sa\nassets/images/bahay-kubo.webp',

  // login/widgets/log_out_flow.dart
  'Log out?': 'Mag-log out?',
  'You will need to sign in again to make offers or message sellers.':
      'Kailangan mong mag-sign in ulit para mag-alok o mag-message sa mga seller.',

  // market/providers/market_product_controller.dart
  'No city or province prices on the map here yet. Showing the region.':
      'Wala pang presyo ng lungsod o probinsya sa mapa rito. Ipinapakita ang rehiyon.',

  'Choose a province to see the prices in its towns.': 'Pumili ng probinsya para makita ang presyo sa mga bayan nito.',
  'No town prices in {province} yet. Showing the province.':
      'Wala pang presyo ng mga bayan sa {province}. Ipinapakita ang probinsya.',

  // market/screens/market_detail_page.dart
  'No data for this market.': 'Walang datos para sa palengkeng ito.',
  'Couldn\'t refresh: {error}': 'Hindi ma-refresh: {error}',
  'DA no longer lists prices for this market.':
      'Hindi na naglalabas ang DA ng presyo para sa palengkeng ito.',
  'Commodity': 'Produkto',
  'Region Avg.': 'Avg. ng Rehiyon',
  'Price (Php)': 'Presyo (Php)',
  'vs Region': 'vs Rehiyon',
  'vs Region compares this market\'s price with its region\'s average on the same day.':
      'Ang vs Rehiyon ay paghahambing ng presyo ng palengkeng ito sa average ng rehiyon nito sa parehong araw.',
  'Location unknown': 'Hindi alam ang lokasyon',
  'Approximate location': 'Tinatayang lokasyon',
  'No current prices': 'Walang kasalukuyang presyo',
  'As of {asOf} · {commodities} {commodities2}': 'Noong {asOf} · {commodities} {commodities2}',
  'commodity': 'produkto',
  'commodities': 'produkto',

  // market/screens/market_page.dart
  'MARKET DASHBOARD': 'DASHBOARD NG MERKADO',
  'Search something/one product': 'Maghanap ng isang produkto',
  'Price Type': 'Uri ng Presyo',
  'Avg. Price (Php)': 'Avg. na Presyo (Php)',
  'No market products match that search.': 'Walang produktong tugma sa hinahanap mo.',
  'DA Bantay Presyo, {daAsOf} (+/- vs a week earlier)':
      'DA Bantay Presyo, {daAsOf} (+/- kumpara sa nakaraang linggo)',
  'Prices from PSA OpenSTAT, {openStatAsOf} average (+/- vs the month before).{da}':
      'Mga presyo mula sa PSA OpenSTAT, average ng {openStatAsOf} (+/- kumpara sa nakaraang buwan).{da}',
  ' Where it has no retail price: {da}.': ' Kung walang presyong tingi roon: {da}.',
  'Prices from {da}.': 'Mga presyo mula sa {da}.',
  'No market prices yet.': 'Wala pang presyo sa merkado.',
  'See Less': 'Bawasan',
  'See More': 'Tingnan Pa',
  'All': 'Lahat',

  // market/screens/market_product_page.dart
  'Dashboard': 'Dashboard',
  'Map': 'Mapa',
  'No data for this product.': 'Walang datos para sa produktong ito.',
  'Markets': 'Mga Palengke',
  'No area prices recorded yet.': 'Wala pang naitalang presyo sa mga lugar.',
  'market': 'palengke',
  'markets': 'palengke',
  'Prices are PSA OpenSTAT monthly {priceType} averages; +/- compares with the month before. Markets are from DA Bantay Presyo, with their own daily prices.{earlier}':
      'Ang mga presyo ay buwanang average na presyong {priceType} ng PSA OpenSTAT; ang +/- ay kumpara sa nakaraang buwan. Mula sa DA Bantay Presyo ang mga palengke, na may sarili nilang arawang presyo.{earlier}',
  '\n* No OpenSTAT price for this region: the average of its DA markets, +/- vs a week earlier.':
      '\n* Walang presyo ang OpenSTAT para sa rehiyong ito: average ito ng mga palengke ng DA rito, +/- kumpara sa nakaraang linggo.',
  '+/- compares with the same region a week earlier. Regions record on different days; each row shows its own latest date on the map.':
      'Ang +/- ay kumpara sa parehong rehiyon noong nakaraang linggo. Magkakaiba ang araw ng pagtatala ng mga rehiyon; makikita sa mapa ang pinakabagong petsa ng bawat isa.',

  // market/widgets/market_price_map.dart
  'No mapped prices for this region yet.': 'Wala pang presyo sa mapa para sa rehiyong ito.',
  'All Regions': 'Lahat ng Rehiyon',
  'All Provinces': 'Lahat ng Probinsya',
  'Hide filters': 'Itago ang mga filter',
  'Show filters': 'Ipakita ang mga filter',

  // market/widgets/market_summary_card.dart
  ' regional average': ' average ng rehiyon',
  'Nationwide average': 'Average sa buong bansa',
  'DTI SRP {dtiSrp}/{unit}': 'DTI SRP {dtiSrp}/{unit}',
  'Lowest{suffix}': 'Pinakamababa{suffix}',
  'Highest{suffix}': 'Pinakamataas{suffix}',
  'Lowest and highest are market prices from {source}.':
      'Mula sa {source} ang pinakamababa at pinakamataas na presyo sa palengke.',
  'Regional average': 'Average ng rehiyon',
  'Provincial average': 'Average ng probinsya',
  'City average': 'Average ng lungsod',
  'Average of DA markets here': 'Average ng mga palengke ng DA rito',
  'Price at one DA market here': 'Presyo sa isang palengke ng DA rito',
  'Price at this market': 'Presyo sa palengkeng ito',
  'Lowest': 'Pinakamababa',
  'Highest': 'Pinakamataas',
  'Nationwide average {nationwideAvg}/{unit}{source}':
      'Average sa buong bansa {nationwideAvg}/{unit}{source}',
  ' · {sampleSize} markets': ' · {sampleSize} palengke',
  'Show price details': 'Ipakita ang detalye ng presyo',
  'Minimize to see the map': 'Paliitin para makita ang mapa',

  // market/widgets/region_markets_sheet.dart
  'Markets in {regionName}': 'Mga palengke sa {regionName}',
  ' · DA Bantay Presyo, {asOf}': ' · DA Bantay Presyo, {asOf}',
  'DA lists no individual markets for this region yet.':
      'Wala pang nakalistang palengke ang DA para sa rehiyong ito.',
  'avg': 'avg',

  // notification/providers/notification_provider.dart
  'Notification': 'Notification',
  'Unknown user': 'Hindi kilalang user',
  'Product': 'Produkto',
  'Produce': 'Produkto',

  // notification/screens/notification_detail_page.dart
  'NOTIFICATION DETAILS': 'DETALYE NG NOTIFICATION',
  'Title': 'Pamagat',
  'Date': 'Petsa',
  'People': 'Mga Tao',
  'Sender': 'Nagpadala',
  'Deleted user': 'Binurang user',
  'Sender email': 'Email ng nagpadala',
  'Recipient': 'Tumanggap',
  'Recipient email': 'Email ng tumanggap',
  'Available': 'Available',
  'Status': 'Status',

  // notification/screens/notification_page.dart
  'NOTIFICATIONS': 'MGA NOTIFICATION',
  'Filter': 'I-filter',
  'Showing: {label}': 'Ipinapakita: {label}',
  'Show All': 'Ipakita Lahat',
  'Mark All as Read': 'Markahang Nabasa Lahat',
  'No notifications yet': 'Wala pang notification',
  'You are all caught up.': 'Nabasa mo na ang lahat.',
  'No {name} notifications.': 'Walang notification para sa {name}.',

  // notification/widgets/notification_card.dart
  'Unread': 'Hindi pa nababasa',

  // orders/providers/order_controller.dart
  'Log in to view orders.': 'Mag-log in para makita ang mga order.',
  'Log in to update orders.': 'Mag-log in para i-update ang mga order.',

  // orders/screens/hand_over_page.dart
  'An order can have up to {maxHandoverPhotos} photos.':
      'Hanggang {maxHandoverPhotos} larawan lang ang puwede sa isang order.',
  '{buyerName} can see it is ready for pickup.': 'Makikita ni {buyerName} na handa na itong kunin.',
  'Marked as shipped. {buyerName} can see the details on the order.':
      'Minarkahang naipadala na. Makikita ni {buyerName} ang mga detalye sa order.',
  'Drop Off at the Center': 'Dalhin sa Center',
  'Hand Over to Courier': 'Ibigay sa Courier',
  'Photo of the produce (optional)': 'Larawan ng produkto (opsyonal)',
  'Show how it was packed and left at the center. {buyerName} sees it on the order.':
      'Ipakita kung paano ito binalot at iniwan sa center. Makikita ito ni {buyerName} sa order.',
  'Show the packed produce or the parcel as handed over. {buyerName} sees it on the order.':
      'Ipakita ang nakabalot na produkto o ang parsela nang ibigay ito. Makikita ito ni {buyerName} sa order.',
  'Mark as Dropped Off': 'Markahang Nadala sa Center',
  'Mark as Shipped': 'Markahang Naipadala',
  'Bagsakan center': 'Bagsakan center',
  'Mark it once the produce is at the center. {buyerName} is told it is ready for pickup.':
      'Markahan ito kapag nasa center na ang produkto. Sasabihan si {buyerName} na handa na itong kunin.',
  'Courier': 'Courier',
  'Not recorded': 'Hindi naitala',
  'Tracking Number': 'Tracking Number',
  'This order has been handed over, so the courier can no longer be changed.':
      'Naibigay na ang order na ito, kaya hindi na mapapalitan ang courier.',
  'Agreed in the offer': 'Napagkasunduan sa alok',
  'Please select the courier you handed it to.': 'Piliin ang courier na pinagbigyan mo.',
  '{buyerName} can copy it from the order.': 'Puwede itong kopyahin ni {buyerName} mula sa order.',
  'Paste tracking number': 'I-paste ang tracking number',
  'The tracking number is optional. You can also send the tracking link in the chat. The courier cannot be changed once the order is marked as shipped.':
      'Opsyonal ang tracking number. Puwede mo ring ipadala ang tracking link sa chat. Hindi na mapapalitan ang courier kapag minarkahang naipadala na ang order.',
  'Order #{id} · {cropName}': 'Order #{id} · {cropName}',
  '{quantity} {unit} for {buyerName}': '{quantity} {unit} para kay {buyerName}',

  // orders/screens/order_page.dart
  'Tracking number copied': 'Nakopya ang tracking number',
  'Order received?': 'Natanggap na ang order?',
  'Only confirm once you have the produce in hand. This closes the deal and cannot be undone.':
      'Kumpirmahin lang kapag hawak mo na ang produkto. Isasara nito ang kasunduan at hindi na ito maibabalik.',
  'Order Received': 'Natanggap Ko Na',
  'Cancel this order?': 'Kanselahin ang order na ito?',
  'The {quantity} {unit} go back on the listing and {userId} will see it was cancelled.':
      'Babalik sa listing ang {quantity} {unit} at makikita ni {userId} na kinansela ito.',
  'Cancel Order': 'Kanselahin ang Order',
  'ORDER #{orderId}': 'ORDER #{orderId}',
  'Order not found.': 'Hindi nahanap ang order.',
  'Sold by {sellerName}': 'Ibinenta ni {sellerName}',
  'Bought by {buyerName}': 'Binili ni {buyerName}',
  'Order': 'Order',
  'Agreed Price': 'Napagkasunduang Presyo',
  'Total': 'Kabuuan',
  'Placed': 'Petsa ng Order',
  'Center': 'Center',
  'Address': 'Address',
  'Method': 'Paraan',
  'Not booked yet': 'Hindi pa naka-book',
  'See chat': 'Tingnan sa chat',
  'Tracking no.': 'Tracking no.',
  'Dropped Off': 'Nadala sa Center',
  'Shipped': 'Naipadala',
  'the seller': 'ng seller',
  'the buyer': 'ng buyer',
  'Photos at Drop-off': 'Mga Larawan sa Pagdala',
  'Photos at Handover': 'Mga Larawan sa Pag-abot',
  'Open Chat with {userId}': 'Buksan ang Chat kay {userId}',
  'Mark as Dropped Off at Center': 'Markahang Nadala sa Center',
  'Tap once you have the produce. Then you can rate the seller.':
      'I-tap kapag nasa iyo na ang produkto. Puwede mo nang i-rate ang seller pagkatapos.',
  '{sellerName} is preparing your order for {name}.':
      'Inihahanda ni {sellerName} ang order mo para sa {name}.',
  'drop-off at {center}': 'pagdala sa {center}',
  'the center': 'center',
  'Once you drop it off or hand it to the courier, mark it here.':
      'Kapag nadala mo na ito o naibigay sa courier, markahan mo rito.',
  'Waiting for {buyerName} to pick it up and confirm.':
      'Hinihintay na kunin at kumpirmahin ito ni {buyerName}.',
  'Waiting for {buyerName} to confirm the order arrived.':
      'Hinihintay na kumpirmahin ni {buyerName} na dumating ang order.',
  'Reviews': 'Mga Review',
  'How was your order from {other}?': 'Kumusta ang order mo mula kay {other}?',
  'How was dealing with {other}?': 'Kumusta katransaksyon si {other}?',
  'Tap a star to rate': 'I-tap ang bituin para mag-rate',
  'Your Review': 'Review Mo',
  '{other}\'s review of you': 'Review ni {other} tungkol sa iyo',
  '{other} has not reviewed you yet.': 'Wala pang review si {other} tungkol sa iyo.',
  'Copy tracking number': 'Kopyahin ang tracking number',
  'Handover photo {index} of {photos}': 'Larawan ng pag-abot {index} ng {photos}',

  // orders/screens/place_order_page.dart
  'ARRANGE PICKUP': 'AYUSIN ANG PICKUP',
  'How will you get it?': 'Paano mo ito kukunin?',
  'Pick up at a bagsakan center': 'Kunin sa bagsakan center',
  'The farmer drops it at the center; you collect it there.':
      'Dadalhin ito ng magsasaka sa center; doon mo kukunin.',
  'The farmer books a courier and shares the tracking number.':
      'Magbu-book ang magsasaka ng courier at ibibigay ang tracking number.',
  'The farmer only offers {delivery} for this listing.':
      '{delivery} lang ang inaalok ng magsasaka para sa listing na ito.',
  'bagsakan center pickup': 'Pickup sa bagsakan center',
  'courier delivery': 'Courier delivery',
  'Which center?': 'Aling center?',
  'Place order · PHP {total}': 'Mag-order · PHP {total}',
  'Payment is settled with the farmer at handover. Kubo does not take payments yet.':
      'Sa magsasaka ang bayad pagkaabot ng produkto. Hindi pa tumatanggap ng bayad ang Kubo.',
  'No bagsakan centers are set up yet. Message the farmer to arrange the handover.':
      'Wala pang bagsakan center. Mag-message sa magsasaka para pag-usapan ang pag-abot.',
  'from {sellerName}': 'mula kay {sellerName}',

  // orders/widgets/order_card.dart
  'from': 'mula kay',
  'to': 'para kay',
  'Order {role} {userId}': 'Order {role} {userId}',
  'Rate {userId}': 'I-rate si {userId}',

  // orders/widgets/order_status_steps.dart
  'This order was cancelled.': 'Kinansela ang order na ito.',
  'In Progress': 'Inaasikaso',
  'Ready for Pickup': 'Handa nang Kunin',
  'Out for Delivery': 'Inihahatid Na',
  'Received': 'Natanggap',

  // profile/models/profile_validation.dart
  'First name is required.': 'Kailangan ang pangalan.',
  'Last name is required.': 'Kailangan ang apelyido.',
  'Contact number is required.': 'Kailangan ang contact number.',
  'Enter a 10-digit mobile number that starts with 9, e.g. 9171234567.':
      'Maglagay ng 10-digit na mobile number na nagsisimula sa 9, hal. 9171234567.',
  'Bio must be 500 characters or fewer.': 'Hanggang 500 character lang ang bio.',
  'Location must be 80 characters or fewer.': 'Hanggang 80 character lang ang lokasyon.',
  'Business name must be 80 characters or fewer.':
      'Hanggang 80 character lang ang pangalan ng negosyo.',
  'Business type must be 40 characters or fewer.': 'Hanggang 40 character lang ang uri ng negosyo.',

  // profile/providers/profile_page_controller.dart
  'Guest': 'Guest',
  'Kubo member': 'Miyembro ng Kubo',
  'Log in to follow sellers.': 'Mag-log in para mag-follow ng mga seller.',

  // profile/screens/account_settings_page.dart
  'Privacy saved.': 'Na-save ang privacy.',
  'Account Settings': 'Account Settings',
  'Account': 'Account',
  'Edit Profile': 'I-edit ang Profile',
  'Update your name, contact number, bio, or photo':
      'I-update ang pangalan, contact number, bio, o larawan mo',
  'Email address': 'Email address',
  'App': 'App',
  'How selling and buying on Kubo works': 'Paano magbenta at bumili sa Kubo',
  'Privacy': 'Privacy',
  'Changes save as soon as you flip a switch. Your listings stay visible in search either way.':
      'Nase-save agad ang pagbabago pagpindot mo ng switch. Makikita pa rin sa search ang mga listing mo.',
  'Public Profile': 'Pampublikong Profile',
  'Off: others see only your name and photo, with a note that your profile is private.':
      'Kapag naka-off: pangalan at larawan mo lang ang makikita ng iba, na may paalalang pribado ang profile mo.',
  'Show Bio': 'Ipakita ang Bio',
  'Your bio in the About tab.': 'Ang bio mo sa tab na Tungkol.',
  'Show Contact Number': 'Ipakita ang Contact Number',
  'Off unless you turn it on. Shows your number in the About tab, so buyers can call or text you.':
      'Naka-off hangga\'t hindi mo ino-on. Ipinapakita ang numero mo sa tab na Tungkol para matawagan o ma-text ka ng mga buyer.',
  'Show Location': 'Ipakita ang Lokasyon',
  'Your town or city on your profile. Your street and exact address are never shown.':
      'Ang bayan o lungsod mo sa profile. Hindi kailanman ipinapakita ang kalye at eksaktong address mo.',
  'Show Followers & Following': 'Ipakita ang Followers at Following',
  'Who follows you and whom you follow. You can always see your own.':
      'Kung sino ang nagfo-follow sa iyo at fina-follow mo. Makikita mo pa rin ang sa iyo.',
  'Selling': 'Pagbebenta',
  'Farm Location': 'Lokasyon ng Sakahan',
  'Put your farm on the map for buyers': 'Ilagay ang sakahan mo sa mapa para sa mga buyer',
  'Bagsakan centers and couriers buyers can choose':
      'Mga bagsakan center at courier na mapipili ng mga buyer',
  'Security': 'Seguridad',
  'Change Password': 'Palitan ang Password',
  'Update your sign-in password': 'I-update ang password mo sa pag-sign in',
  'Legal': 'Legal',
  'The rules for buying and selling on Kubo': 'Ang mga patakaran sa pagbili at pagbenta sa Kubo',
  'What we collect, who sees it, and your rights':
      'Ano ang kinokolekta namin, sino ang nakakakita, at ang mga karapatan mo',
  'Session': 'Session',
  'End this session on this device': 'Tapusin ang session sa device na ito',
  'Delete Account': 'Burahin ang Account',
  'Permanently delete your account and personal information':
      'Permanenteng burahin ang account at personal na impormasyon mo',
  'Your account settings are protected by your sign-in session. Contact support before changing account ownership or email details.':
      'Protektado ng sign-in session mo ang account settings. Makipag-ugnayan sa support bago palitan ang may-ari o email ng account.',

  // profile/screens/change_password_page.dart
  'Enter your current password.': 'Ilagay ang kasalukuyan mong password.',
  'Choose a new password.': 'Pumili ng bagong password.',
  'The passwords you typed will be cleared.': 'Mabubura ang mga password na tinype mo.',
  'Current Password': 'Kasalukuyang Password',
  'Update Password': 'I-update ang Password',

  // profile/screens/edit_profile_page.dart
  'Choose your region.': 'Piliin ang rehiyon mo.',
  'Choose your province.': 'Piliin ang probinsya mo.',
  'Choose your city or municipality.': 'Piliin ang lungsod o munisipalidad mo.',
  'Choose your barangay.': 'Piliin ang barangay mo.',
  'ZIP code is required.': 'Kailangan ang ZIP code.',
  'ZIP codes have 4 digits.': '4 na numero ang ZIP code.',
  'Fix the field marked in red.': 'Ayusin ang field na may markang pula.',
  'Fix the {count} fields marked in red.': 'Ayusin ang {count} field na may markang pula.',
  'Save Changes?': 'I-save ang mga Pagbabago?',
  'You have changes on this page that are not saved yet.':
      'May mga pagbabago sa page na ito na hindi pa nase-save.',
  'Your profile will be updated with these changes.':
      'Maa-update ang profile mo gamit ang mga pagbabagong ito.',
  'Keep Editing': 'Ituloy ang Pag-edit',
  'Change photo': 'Palitan ang larawan',
  '* Required. Buyers and sellers need your contact number and address to arrange the handover.':
      '* Kailangan. Kailangan ng mga buyer at seller ang contact number at address mo para maayos ang pag-abot.',
  'First Name *': 'Pangalan *',
  'Last Name *': 'Apelyido *',
  'Contact Number *': 'Contact Number *',
  'Location / City': 'Lokasyon / Lungsod',
  'Business Name': 'Pangalan ng Negosyo',
  'Business Type': 'Uri ng Negosyo',
  'Bio': 'Bio',
  'Preferred Address': 'Pangunahing Address',
  'Add Another Address': 'Magdagdag ng Isa Pang Address',
  'Region *': 'Rehiyon *',
  'Province *': 'Probinsya *',
  'Choose a region first': 'Pumili muna ng rehiyon',
  'City / Municipality *': 'Lungsod / Munisipalidad *',
  'Choose a province first': 'Pumili muna ng probinsya',
  'Barangay *': 'Barangay *',
  'Choose a city or municipality first': 'Pumili muna ng lungsod o munisipalidad',
  'ZIP Code *': 'ZIP Code *',
  '4 digits': '4 na numero',
  'Street Details (optional)': 'Detalye ng Kalye (opsyonal)',
  'Landmark (optional)': 'Palatandaan (opsyonal)',

  // profile/screens/follow_list_page.dart
  'Followers': 'Followers',
  'Following': 'Following',
  'No followers yet.': 'Wala pang follower.',
  'Not following anyone yet.': 'Wala pang fina-follow.',

  // profile/screens/farm_location_page.dart
  'Your phone is outside the Philippines. Move the map to your farm instead.':
      'Nasa labas ng Pilipinas ang telepono mo. Igalaw na lang ang mapa papunta sa sakahan mo.',
  'Could not get your location. Move the map to your farm instead.':
      'Hindi makuha ang lokasyon mo. Igalaw na lang ang mapa papunta sa sakahan mo.',
  'Kubo may not use your location. Allow it in system settings, or move the map to your farm instead.':
      'Hindi pinapayagang gamitin ng Kubo ang lokasyon mo. Payagan ito sa settings ng telepono, o igalaw na lang ang mapa papunta sa sakahan mo.',
  'No GPS signal yet. Try again outdoors, or move the map to your farm instead.':
      'Wala pang GPS signal. Subukan ulit sa labas, o igalaw na lang ang mapa papunta sa sakahan mo.',
  'Farm saved. Kubo will check it before its pin shows on the map.':
      'Na-save ang sakahan. Susuriin ito ng Kubo bago lumabas ang pin nito sa mapa.',
  'Farm saved.': 'Na-save ang sakahan.',
  'Move Your Farm?': 'Ililipat ang Sakahan Mo?',
  'Your farm is verified. Changing it sends it back to Kubo for checking, and until then buyers see your listings at your town.':
      'Verified ang sakahan mo. Kapag binago ito, susuriin ulit ito ng Kubo, at hanggang doon ay sa bayan mo makikita ng mga buyer ang mga listing mo.',
  'Move Farm': 'Ilipat ang Sakahan',
  'Farm Address': 'Address ng Sakahan',
  'Pin on the Map': 'Pin sa Mapa',
  'Move the map until the pin sits on your farm.': 'Igalaw ang mapa hanggang tumapat ang pin sa sakahan mo.',
  'Put the pin on your farm: move the map, or use your location.':
      'Itapat ang pin sa sakahan mo: igalaw ang mapa, o gamitin ang lokasyon mo.',
  'Once Kubo verifies your farm, everyone on Kubo can see this pin on the map. Until then they only see your town. Your street and landmark are only shown to buyers of your farm pickup orders.':
      'Kapag na-verify ng Kubo ang sakahan mo, makikita ng lahat sa Kubo ang pin na ito sa mapa. Hanggang doon, bayan mo lang ang makikita nila. Ang kalye at landmark mo ay ipinapakita lang sa mga buyer ng mga order mong kukunin sa sakahan.',
  'Add Your Farm': 'Idagdag ang Sakahan Mo',
  'Show buyers where your produce comes from. Kubo checks each farm before its pin shows on the map.':
      'Ipakita sa mga buyer kung saan galing ang ani mo. Sinusuri ng Kubo ang bawat sakahan bago lumabas ang pin nito sa mapa.',
  'Waiting for Kubo to Check': 'Hinihintay ang Pagsusuri ng Kubo',
  'Until then, buyers see your listings at your town on the map.':
      'Hanggang doon, sa bayan mo makikita ng mga buyer ang mga listing mo sa mapa.',
  'Verified Farm': 'Verified na Sakahan',
  'Buyers see your listings at this pin on the map.':
      'Sa pin na ito sa mapa makikita ng mga buyer ang mga listing mo.',
  'Not Verified': 'Hindi Na-verify',
  'Kubo could not verify this farm. Correct the address or pin, then save to send it for another check. Until then, buyers see your listings at your town.':
      'Hindi ma-verify ng Kubo ang sakahang ito. Itama ang address o pin, saka i-save para masuri muli. Hanggang doon, sa bayan mo makikita ng mga buyer ang mga listing mo.',

  // profile/screens/fulfillment_settings_page.dart
  'This listing now uses its own pickup and delivery options.':
      'Sarili nang pickup at delivery ang gamit ng listing na ito.',
  'This listing now follows your profile settings.':
      'Sumusunod na ang listing na ito sa settings ng profile mo.',
  'Pickup and delivery options saved.': 'Na-save ang mga opsyon sa pickup at delivery.',
  'Listing Pickup & Delivery': 'Pickup at Delivery ng Listing',
  'Ships from': 'Galing sa',
  'Add an address to your profile': 'Magdagdag ng address sa profile mo',
  'Buyers choosing courier delivery see "Pickup from" this area: your farm\'s town, or your profile address until you add a farm. Change them in Farm Location or Edit Profile.':
      'Makikita ng mga buyer na pipili ng courier delivery ang "Pickup mula sa" lugar na ito: ang bayan ng sakahan mo, o ang address sa profile mo hangga\'t wala ka pang sakahan. Palitan ang mga ito sa Lokasyon ng Sakahan o I-edit ang Profile.',
  'Save': 'I-save',
  'Use My Profile Settings': 'Gamitin ang Settings ng Profile Ko',
  'This listing has its own centers and couriers. Your profile settings are not changed.':
      'May sariling mga center at courier ang listing na ito. Hindi nagbabago ang settings ng profile mo.',
  'This listing offers the centers and couriers set on your profile.':
      'Inaalok ng listing na ito ang mga center at courier na nakatakda sa profile mo.',
  'Bagsakan Centers': 'Mga Bagsakan Center',
  'Any center': 'Kahit anong center',
  'Couriers': 'Mga Courier',
  'Any courier': 'Kahit anong courier',
  'These come from your profile. To change them for every listing, go to Account settings → Pickup & delivery. To change them for this listing only, turn off "Use my profile settings".':
      'Galing ang mga ito sa profile mo. Para baguhin sa lahat ng listing, pumunta sa Account settings → Pickup at delivery. Para sa listing na ito lang, i-off ang "Gamitin ang settings ng profile ko".',
  'Bagsakan centers you drop off at': 'Mga bagsakan center na pinagdadalhan mo',
  'None ticked: buyers can pick any center.':
      'Walang tsek: puwedeng pumili ang mga buyer ng kahit anong center.',
  'Buyers can only pick the {centers} ticked.':
      'Ang {centers} na may tsek lang ang mapipili ng mga buyer.',
  'Couriers You Can Book': 'Mga Courier na Kaya Mong I-book',
  'None ticked: buyers can pick any courier.':
      'Walang tsek: puwedeng pumili ang mga buyer ng kahit anong courier.',
  'Buyers can only pick the {couriers} ticked.':
      'Ang {couriers} na may tsek lang ang mapipili ng mga buyer.',
  'Listings you gave their own options keep them.':
      'Hindi magbabago ang mga listing na binigyan mo ng sariling opsyon.',

  // profile/screens/profile_page.dart
  'Listing removed.': 'Inalis ang listing.',
  'Marked as sold out.': 'Minarkahang sold out.',
  '{displayName} on Kubo': '{displayName} sa Kubo',
  'View this profile: {link}': 'Tingnan ang profile na ito: {link}',
  'Report This Profile': 'I-report ang Profile na Ito',
  'List not available': 'Hindi available ang listahan',
  '{displayName} turned off their {name} list.':
      'Ini-off ni {displayName} ang listahan niya ng {name}.',
  'followers': 'follower',
  'following': 'fina-follow',
  'Listings not available': 'Hindi available ang mga listing',
  'This profile is private. Their listings still show in search and on the map.':
      'Pribado ang profile na ito. Makikita pa rin sa search at sa mapa ang mga listing nito.',
  'Log in to message sellers.': 'Mag-log in para mag-message sa mga seller.',
  '{name} has no listings to ask about yet.': 'Wala pang listing si {name} na mapagtatanungan.',
  'Your profile is private. Others see only your name and photo. Change it in Account settings.':
      'Pribado ang profile mo. Pangalan at larawan mo lang ang nakikita ng iba. Palitan ito sa Account settings.',
  'Could not load orders': 'Hindi ma-load ang mga order',
  'No orders yet': 'Wala pang order',
  'When an offer is accepted, arrange pickup or delivery from the chat and it shows up here.':
      'Kapag tinanggap ang isang alok, ayusin ang pickup o delivery sa chat at lalabas ito rito.',
  'Browse Listings': 'Tumingin ng mga Listing',
  'Filter orders': 'I-filter ang mga order',
  'Show: {orderFilter}': 'Ipakita: {orderFilter}',
  'You have not bought anything yet.': 'Wala ka pang nabibili.',
  'You have not sold anything yet.': 'Wala ka pang naibebenta.',
  'Bought': 'Binili',
  'Your listings will appear here once you add them.':
      'Lalabas dito ang mga listing mo kapag nagdagdag ka.',
  'This profile has not posted any listings yet.':
      'Wala pang naka-post na listing ang profile na ito.',
  'No reviews yet': 'Wala pang review',
  'After a completed order, buyers and sellers you deal with can rate you here.':
      'Pagkatapos ng isang order, puwede kang i-rate dito ng mga buyer at seller na nakatransaksyon mo.',
  'This profile has no reviews yet.': 'Wala pang review ang profile na ito.',
  'Share Profile': 'I-share ang Profile',
  'From Buyers': 'Mula sa mga Buyer',
  'From Sellers': 'Mula sa mga Seller',
  'Filter by stars': 'I-filter ayon sa bituin',
  'All Stars': 'Lahat ng Bituin',
  '{star} star{s}': '{star} bituin',
  '★ All stars': '★ Lahat ng bituin',
  'Sort reviews': 'Ayusin ang mga review',
  'Newest': 'Pinakabago',
  'Highest Rated': 'Pinakamataas na Rating',
  'Lowest Rated': 'Pinakamababang Rating',
  'Sort: {order}': 'Ayos: {order}',
  'No reviews match these filters.': 'Walang review na tugma sa mga filter na ito.',
  'Date Joined': 'Petsa ng Pagsali',
  'Business': 'Negosyo',
  'Type': 'Uri',
  'Contact': 'Contact',
  'About': 'Tungkol',
  'You have not written a bio yet. Tell buyers what you grow and where.':
      'Wala ka pang bio. Sabihin sa mga buyer kung ano at saan ka nagtatanim.',
  'No bio yet.': 'Wala pang bio.',
  'Add a Bio': 'Magdagdag ng Bio',
  'Account Details': 'Detalye ng Account',
  'Profile Analytics': 'Analytics ng Profile',
  'Listings': 'Mga Listing',
  'Rating': 'Rating',
  'Completed Orders': 'Mga Natapos na Order',
  'Member Since': 'Miyembro Mula',
  'No saved listings yet': 'Wala pang na-save na listing',
  'Saved items will appear here when you favorite a listing.':
      'Lalabas dito ang mga listing na ni-like mo.',
  'See Details': 'Tingnan ang Detalye',
  '{completedOrders} sold': '{completedOrders} nabenta',

  // profile/screens/profile_photo_editor_page.dart
  'This image could not be edited.': 'Hindi ma-edit ang larawang ito.',
  'Could not edit image: {error}': 'Hindi ma-edit ang larawan: {error}',
  'Adjust Profile Photo': 'Ayusin ang Larawan sa Profile',
  'Use this photo': 'Gamitin ang larawang ito',
  'Rotate left': 'Iikot pakaliwa',
  'Rotate right': 'Iikot pakanan',

  // profile/widgets/complete_profile_prompt.dart
  'Complete your profile first': 'Kumpletuhin muna ang profile mo',
  'Add your {and} to {toDo}. Buyers and sellers need them to arrange the handover.':
      'Idagdag ang {and} mo para {toDo}. Kailangan ito ng mga buyer at seller para maayos ang pag-abot.',
  ' and ': ' at ',
  'Complete Profile': 'Kumpletuhin ang Profile',

  // profile/widgets/delete_account_flow.dart
  'Could not check your account. Check your connection and try again.':
      'Hindi matingnan ang account mo. Tingnan ang koneksyon mo at subukan ulit.',
  'Your account has been deleted.': 'Nabura na ang account mo.',
  'Delete your account?': 'Burahin ang account mo?',
  'This cannot be undone. Your name, email, contact number, password, photo, addresses and followers are deleted, and your listings are taken down.\n\nOrders, reviews and the chat messages you sent stay for the other people involved, shown as "Deleted User".':
      'Hindi na ito maibabalik. Buburahin ang pangalan, email, contact number, password, larawan, mga address at follower mo, at aalisin ang mga listing mo.\n\nMananatili para sa ibang kasangkot ang mga order, review at mensaheng ipinadala mo, at lalabas na mula sa "Deleted User".',
  'What is deleted and what stays': 'Ano ang buburahin at ano ang mananatili',
  'Your password': 'Password mo',
  'Type DELETE to confirm': 'I-type ang DELETE para kumpirmahin',

  // profile/widgets/message_listing_picker.dart
  'Message {sellerName} about': 'Mag-message kay {sellerName} tungkol sa',
  'Pick a listing to start the chat on.': 'Pumili ng listing na pagsisimulan ng chat.',

  // profile/widgets/profile_header_card.dart
  'Follow': 'I-follow',
  'View Profile Photo': 'Tingnan ang Larawan sa Profile',
  'Change Profile Photo': 'Palitan ang Larawan sa Profile',
  'Your profile photo': 'Larawan mo sa profile',
  'Profile photo of {name}': 'Larawan sa profile ni {name}',

  // profile/widgets/profile_section_tab_bar.dart
  'Orders': 'Mga Order',

  // report/screens/report_page.dart
  'Report submitted successfully.': 'Naipadala ang report.',
  'REPORT': 'MAG-REPORT',
  'Help us improve Kubo': 'Tulungan kaming pagandahin ang Kubo',
  'Share feedback or tell us about a problem.':
      'Magbigay ng feedback o sabihin sa amin ang problema.',
  'Subject': 'Paksa',
  'What is this report about?': 'Tungkol saan ang report na ito?',
  'Enter a subject': 'Ilagay ang paksa',
  'Feedback': 'Feedback',
  'Bug Report': 'Report ng Bug',
  'Other': 'Iba pa',
  'Describe your feedback or issue': 'Ilarawan ang feedback o problema mo',
  'Enter a message': 'Ilagay ang mensahe',
  'Submit Report': 'Ipadala ang Report',

  // report/screens/report_target_page.dart
  'Log in to report {profile}.': 'Mag-log in para mag-report ng {profile}.',
  'a listing': 'listing',
  'a profile': 'profile',
  'Thanks for your report. We will look into it.': 'Salamat sa report mo. Titingnan namin ito.',
  'Tell us why you are reporting this.': 'Sabihin kung bakit mo ito nire-report.',
  'listing': 'listing',
  'profile': 'profile',
  'REPORT {name}': 'I-REPORT ANG {name}',
  'You are reporting': 'Nire-report mo',
  'Why are you reporting this {what}?': 'Bakit mo nire-report ang {what} na ito?',
  'For example: misleading photos or details, a price that is not real, or produce that is not allowed.':
      'Halimbawa: nakalilitong larawan o detalye, presyong hindi totoo, o produktong bawal.',
  'For example: a scam, asking to be paid outside the app, harassment, or a fake account.':
      'Halimbawa: panloloko, pagpapabayad sa labas ng app, panghaharas, o pekeng account.',
  'Write your reason': 'Isulat ang dahilan mo',
  'Sold by {sellerLabel}': 'Ibinebenta ni {sellerLabel}',
  'Member since {joinedLabel}': 'Miyembro mula {joinedLabel}',
  '{listingCount} listing{s}': '{listingCount} listing',

  // reviews/screens/produce_reviews_page.dart
  'Could not refresh the reviews. {message}': 'Hindi ma-refresh ang mga review. {message}',
  '{name} REVIEWS': 'MGA REVIEW NG {name}',
  '{sellerName}\'s {cropName}, as rated by buyers':
      '{cropName} ni {sellerName}, ayon sa rating ng mga buyer',
  'No reviews for {cropName} yet.': 'Wala pang review ang {cropName}.',

  // reviews/screens/write_review_page.dart
  'A review can have up to {maxReviewPhotos} photos or videos.':
      'Hanggang {maxReviewPhotos} larawan o video lang ang puwede sa isang review.',
  'Some photos or videos could not be uploaded. Please use JPG, PNG, or WebP photos, or MP4, MOV, or WebM videos.':
      'May mga larawan o video na hindi na-upload. Gumamit ng larawang JPG, PNG, o WebP, o video na MP4, MOV, o WebM.',
  'Thanks! Your review of {otherName} is posted.':
      'Salamat! Naka-post na ang review mo kay {otherName}.',
  'Your rating and review have not been posted.': 'Hindi pa naka-post ang rating at review mo.',
  'RATE YOUR DEAL': 'I-RATE ANG KASUNDUAN',
  'How was your order from {otherName}?': 'Kumusta ang order mo mula kay {otherName}?',
  'How was dealing with {otherName}?': 'Kumusta katransaksyon si {otherName}?',
  'Tell others about it (Optional)': 'Ikuwento sa iba (Opsyonal)',
  'Was the produce fresh? Did it match the photos? How was the handover?':
      'Sariwa ba ang produkto? Tugma ba sa mga larawan? Kumusta ang pag-abot?',
  'Was the buyer on time and easy to deal with?': 'Nasa oras ba at madaling kausap ang buyer?',
  'Optional: Photos or short videos (up to 10 MB) of the produce or packaging':
      'Opsyonal: Mga larawan o maiikling video (hanggang 10 MB) ng produkto o balot',
  'Optional: Photos or short videos (up to 10 MB) of the handover':
      'Opsyonal: Mga larawan o maiikling video (hanggang 10 MB) ng pag-abot',
  'Add Photos or Videos': 'Magdagdag ng Larawan o Video',
  'Your review is public and shows on {otherName}\'s profile. You can\'t edit it later.':
      'Pampubliko ang review mo at makikita sa profile ni {otherName}. Hindi mo na ito mae-edit pagkatapos.',
  'Saving photos…': 'Sine-save ang mga larawan…',
  'Uploading photos… {percent}%': 'Ina-upload ang mga larawan… {percent}%',
  'Submit Review': 'Ipadala ang Review',
  'What went well? (Optional)': 'Ano ang maganda? (Opsyonal)',
  '{by} {otherName} · Order #{id}': '{by} {otherName} · Order #{id}',
  'Sold by': 'Ibinenta ni',
  'Bought by': 'Binili ni',

  // reviews/widgets/rating_summary_card.dart
  '{count} review{s}': '{count} review',

  // reviews/widgets/review_card.dart
  'Review photo {index} of {photos}': 'Larawan ng review {index} ng {photos}',
  'Buyer': 'Buyer',
  'Seller': 'Seller',

  // saved/providers/saved_listings_controller.dart
  'Log in to see your saved listings.': 'Mag-log in para makita ang mga na-save mong listing.',

  // saved/screens/saved_listings_page.dart
  'SAVED': 'MGA NA-SAVE',
  'Could not load saved listings': 'Hindi ma-load ang mga na-save na listing',
  'Tap the heart on a listing to keep track of it here.':
      'I-tap ang puso sa isang listing para mabalikan mo ito rito.',

  // search/screens/search_page.dart
  'Removed "{query}" from recent searches': 'Inalis ang "{query}" sa mga kamakailang hinanap',
  'Search produce, towns or sellers': 'Maghanap ng produkto, bayan o seller',
  'Search for "{typed}"': 'Hanapin ang "{typed}"',
  'Search for {typed}': 'Hanapin ang {typed}',
  '{listingCount} listings': '{listingCount} listing',
  'Town': 'Bayan',
  'Recent Searches': 'Mga Kamakailang Hinanap',
  'Your recent searches will appear here once you search for something.':
      'Lalabas dito ang mga hinanap mo kapag may hinanap ka na.',
  'Search Suggestions': 'Mga Mungkahing Hanapin',
  'Could not load suggestions. Check your connection and try again.':
      'Hindi ma-load ang mga mungkahi. Tingnan ang koneksyon mo at subukan ulit.',
  'Suggestions will appear here once growers post listings.':
      'Lalabas dito ang mga mungkahi kapag nag-post na ng listing ang mga magsasaka.',
  'Keep typing to search': 'Magpatuloy sa pag-type para maghanap',
  'Enter at least {minQueryLength} characters to begin search.':
      'Maglagay ng hindi bababa sa {minQueryLength} character para maghanap.',

  // search/screens/search_results_page.dart
  'Could not reach the Kubo server. Try again.': 'Hindi maabot ang Kubo server. Subukan ulit.',
  'Results for "{query}"': 'Mga resulta para sa "{query}"',
  'No results within {amount} km. Try a wider radius.':
      'Walang resulta sa loob ng {amount} km. Lakihan ang radius.',
  'No listings match "{query}" yet. Try a shorter or different word.':
      'Wala pang listing na tugma sa "{query}". Subukan ang mas maikli o ibang salita.',

  // search/widgets/search_suggestion_card.dart
  'Search for {text}': 'Hanapin ang {text}',

  // shared/data/app_updates.dart
  'The update could not be downloaded ({statusCode}). Please try again later.':
      'Hindi ma-download ang update ({statusCode}). Pakisubukan ulit mamaya.',
  'Update cancelled.': 'Kinansela ang update.',
  'The update could not be downloaded. Check your internet connection and try again.':
      'Hindi ma-download ang update. Tingnan ang iyong internet connection at subukan ulit.',
  'The downloaded file is not the right Kubo update. Please tell the Kubo team.':
      'Hindi tamang Kubo update ang na-download. Pakisabihan ang Kubo team.',
  'Could not open the installer. Please try again.': 'Hindi mabuksan ang installer. Pakisubukan ulit.',

  // shared/data/api_request.dart
  'Cannot reach the Kubo server at {baseUrl}. Check that the backend is running (`npm run dev` in backend/) and, on a physical phone, that API_BASE_URL points at the LAN IP of this machine.':
      'Hindi maabot ang Kubo server sa {baseUrl}. Tingnan kung tumatakbo ang backend (`npm run dev` sa backend/) at, sa totoong telepono, kung nakaturo ang API_BASE_URL sa LAN IP ng computer na ito.',
  'Cannot connect to Kubo. Check your internet connection. If it is working, the server may be starting up, which can take up to a minute. Please try again shortly.':
      'Hindi makakonekta sa Kubo. Tingnan ang iyong internet connection. Kung maayos ito, baka nagsisimula pa ang server, na puwedeng tumagal nang hanggang isang minuto. Pakisubukan ulit maya-maya.',
  'Request failed ({statusCode})': 'Hindi nagtagumpay ang request ({statusCode})',

  // shared/data/earnings_service.dart
  'Listing': 'Listing',

  // shared/data/image_bytes_cache.dart
  'The photo at {uri} is an empty file.': 'Walang laman ang file ng larawan sa {uri}.',

  // shared/data/market_service.dart
  'nationwide': 'sa buong bansa',
  'in {areaName}': 'sa {areaName}',
  'in {region}': 'sa {region}',

  // shared/data/message_service.dart
  'User': 'User',

  // shared/data/negotiation_service.dart
  'Pickup at {center}': 'Pickup sa {center}',
  'a bagsakan center': 'isang bagsakan center',
  '{courier} delivery': '{courier} delivery',

  // shared/data/order_service.dart
  'Cancelled': 'Kinansela',

  // shared/data/review_service.dart
  'Kubo user': 'User ng Kubo',

  // shared/data/seller_stats.dart
  'Member since {month} {year}': 'Miyembro mula {month} {year}',
  'No completed deals yet': 'Wala pang natapos na kasunduan',
  '1 completed deal': '1 natapos na kasunduan',
  '{completedDeals} completed deals': '{completedDeals} natapos na kasunduan',
  'Usually answers offers within an hour': 'Karaniwang sumasagot sa alok sa loob ng isang oras',
  'Usually answers offers within {hours} hours':
      'Karaniwang sumasagot sa alok sa loob ng {hours} oras',
  'Usually answers offers within a day': 'Karaniwang sumasagot sa alok sa loob ng isang araw',
  'Usually answers offers within {days} days':
      'Karaniwang sumasagot sa alok sa loob ng {days} araw',

  // shared/data/synthetic_records.dart
  'Recently posted': 'Kaka-post lang',
  'Posted {date}': 'Na-post noong {date}',

  // shared/data/trip_estimate.dart
  '{minutes} min': '{minutes} min',
  '{hours} hr': '{hours} oras',
  '{hours} hr {rest} min': '{hours} oras {rest} min',

  // shared/widgets/kubo_bottom_navigation_bar.dart
  'Create a listing, needs a complete profile':
      'Gumawa ng listing, kailangan ang kumpletong profile',
  'Create a listing': 'Gumawa ng listing',

  // shared/widgets/kubo_discard_changes.dart
  'Discard Changes?': 'Itapon ang mga Pagbabago?',

  // shared/widgets/kubo_icon_action_button.dart
  ', {badgeCount} unread': ', {badgeCount} hindi pa nababasa',

  // shared/widgets/kubo_map_controls.dart
  'Zoom in': 'Palapitin',
  'Zoom out': 'Palayuin',

  // shared/widgets/kubo_password_checklist.dart
  'Password requirements': 'Mga kailangan sa password',
  'done': 'tapos na',
  'not yet': 'hindi pa',

  // shared/widgets/kubo_password_field.dart
  'Show password': 'Ipakita ang password',
  'Hide password': 'Itago ang password',

  // shared/widgets/kubo_photo_viewer.dart
  'Photo {index} of {count}': 'Larawan {index} ng {count}',
  'Photo': 'Larawan',

  // shared/widgets/kubo_picker_field.dart
  'Loading...': 'Naglo-load...',
  'Search {name}': 'Hanapin ang {name}',
  'No matches': 'Walang tugma',

  // shared/widgets/kubo_save_button.dart
  '{title} removed from saved': 'Inalis ang {title} sa mga na-save',
  'Could not update saved listings': 'Hindi ma-update ang mga na-save na listing',
  'Remove {title} from saved': 'Alisin ang {title} sa mga na-save',
  'Save {title}': 'I-save ang {title}',

  // shared/widgets/kubo_search_field.dart
  'Clear search': 'I-clear ang search',

  // shared/widgets/kubo_skeleton.dart
  'Loading listings': 'Nilo-load ang mga listing',
  'Loading': 'Naglo-load',

  // shared/widgets/kubo_star_rating.dart
  '{amount} out of 5 stars': '{amount} sa 5 bituin',
  ' · {count} review{s}': ' · {count} review',

  // shared/widgets/kubo_undo_snackbar.dart
  'Undo': 'Ibalik',

  // shared/widgets/kubo_video.dart
  'Video': 'Video',
  'play': 'i-play',
  'This video could not be played.': 'Hindi ma-play ang video na ito.',
  'Back 10 seconds': 'Bumalik ng 10 segundo',
  'Replay': 'Ulitin',
  'Pause': 'I-pause',
  'Play': 'I-play',
  'Forward 10 seconds': 'Umabante ng 10 segundo',
  'Mute': 'I-mute',
  'Unmute': 'I-unmute',

  // shared/widgets/language_picker.dart
  'Listings and messages stay in the language they were written in.':
      'Mananatili ang mga listing at mensahe sa wikang ginamit sa pagsulat.',

  // shared/widgets/photo_picker_strip.dart
  'Choose Photos': 'Pumili ng mga Larawan',
  'Record a Video': 'Mag-record ng Video',
  'Up to 10 MB, about a minute of video': 'Hanggang 10 MB, mga isang minutong video',
  'Choose a Video': 'Pumili ng Video',
  '{tooLarge} Try a shorter clip.': '{tooLarge} Subukan ang mas maikling clip.',
  'Could not open your videos.': 'Hindi mabuksan ang mga video mo.',
  'Only the first {accepted} were added. You can add up to {max} photos.':
      'Ang unang {accepted} lang ang naidagdag. Hanggang {max} larawan ang puwede.',
  'Photo {i}': 'Larawan {i}',
  'Remove photo {i}': 'Alisin ang larawan {i}',
  '+ Add Photo': '+ Magdagdag ng Larawan',

  // shared/widgets/trip_estimate_line.dart
  'In the same town as {otherParty}': 'Kapareho ng bayan {otherParty}',
  'About {kmLabel} from {otherParty}': 'Mga {kmLabel} mula sa lugar {otherParty}',
  'A long trip for fresh produce. Agree on how it will be packed and kept cool.':
      'Mahabang biyahe ito para sa sariwang produkto. Pag-usapan kung paano ito ibabalot at pananatilihing malamig.',
  'Far away: perishable produce may lose quality on the way.':
      'Malayo: baka bumaba ang kalidad ng madaling masirang produkto sa biyahe.',

  // Texts kept in lists and enums, translated where they are shown.

  // Listing options
  'Vegetables': 'Gulay',
  'Leafy greens, root crops, gourds, tomatoes': 'Dahong gulay, lamang-ugat, kalabasa, kamatis',
  'Fruits': 'Prutas',
  'Mangoes, bananas, citrus, berries': 'Mangga, saging, citrus, berry',
  'Grains': 'Butil',
  'Rice, corn, and other cereals': 'Bigas, mais, at iba pang butil',
  'Legumes': 'Munggo at Beans',
  'Beans, peas, mongo, peanuts': 'Sitaw, gisantes, munggo, mani',
  'Herbs': 'Herbs',
  'Tanglad, basil, oregano, pandan': 'Tanglad, basil, oregano, pandan',
  'Spices': 'Pampalasa',
  'Garlic, ginger, chili, onion': 'Bawang, luya, sili, sibuyas',
  'Premium': 'Premium',
  'Uniform size and color, no blemishes. Market or gift ready.':
      'Pare-pareho ang laki at kulay, walang gasgas. Handa nang ibenta o ipangregalo.',
  'Standard': 'Standard',
  'Good everyday produce with minor variation in size or look.':
      'Maayos na pang-araw-araw na produkto, may kaunting pagkakaiba sa laki o itsura.',
  'Imperfect': 'May Depekto',
  'Odd shapes or small blemishes, just as fresh. Usually priced lower.':
      'Kakaiba ang hugis o may kaunting gasgas, pero kasing-sariwa. Karaniwang mas mura.',
  'Conventional': 'Karaniwan',
  'Grown with standard farm inputs.': 'Itinanim gamit ang karaniwang abono at pamatay-peste.',
  'Organic': 'Organic',
  'No synthetic fertilizers or pesticides.': 'Walang kemikal na abono o pestisidyo.',
  'Pesticide-free': 'Walang Pestisidyo',
  'No pesticides used, may use synthetic fertilizer.':
      'Walang pestisidyo, maaaring may kemikal na abono.',
  'kg': 'kg',
  'g': 'g',
  'lb': 'lb',
  'oz': 'oz',
  'piece': 'piraso',
  'liter': 'litro',
  'ml': 'ml',

  // Description templates
  'Casual': 'Kaswal',
  'Simple': 'Simple',
  'Bullet Points': 'Naka-bullet',
  'Write My Own': 'Ako ang Magsusulat',

  // Why an offer was declined
  'Selected bagsakan is too far': 'Masyadong malayo ang napiling bagsakan',
  'Courier not available in my area': 'Walang ganitong courier sa lugar ko',
  'Price Too Low': 'Masyadong Mababa ang Presyo',

  // Review tags and ratings
  'Fresh Produce': 'Sariwang Produkto',
  'As Described': 'Tugma sa Paglalarawan',
  'Well Packed': 'Maayos ang Balot',
  'On Time': 'Nasa Oras',
  'Fair Price': 'Tamang Presyo',
  'Friendly': 'Mabait',
  'Smooth Deal': 'Maayos na Transaksyon',
  'Clear Communication': 'Malinaw Kausap',
  'Poor': 'Hindi Maganda',
  'Fair': 'Puwede Na',
  'Good': 'Maayos',
  'Very Good': 'Napakaayos',
  'Excellent': 'Napakahusay',

  // Notification filters and titles
  'Offers': 'Mga Alok',
  'New Message': 'Bagong Mensahe',
  'New Offer': 'Bagong Alok',
  'Offer Update': 'Update sa Alok',
  'Delivered': 'Natanggap Na',
  'New Review': 'Bagong Review',

  // Market groups and price types
  'Rice & Corn': 'Bigas at Mais',
  'Fruit Vegetables': 'Gulay na Bunga',
  'Leafy Vegetables': 'Dahong Gulay',
  'Root Crops': 'Lamang-ugat',
  'Beans & Legumes': 'Munggo at Beans',
  'Spices & Condiments': 'Pampalasa',
  'Commercial Crops': 'Komersyal na Pananim',
  'Retail': 'Tingi',
  'Wholesale': 'Pakyawan',
  'Farmgate': 'Farmgate',
  'retail': 'tingi',
  'wholesale': 'pakyawan',
  'farmgate': 'farmgate',

  // Days
  'Monday': 'Lunes',
  'Tuesday': 'Martes',
  'Wednesday': 'Miyerkules',
  'Thursday': 'Huwebes',
  'Friday': 'Biyernes',
  'Saturday': 'Sabado',
  'Sunday': 'Linggo',
  'Mon': 'Lun',
  'Tue': 'Mar',
  'Wed': 'Miy',
  'Thu': 'Huw',
  'Fri': 'Biy',
  'Sat': 'Sab',
  'Sun': 'Lin',

  // Password rules
  'At least {minLength} characters': 'Hindi bababa sa {minLength} character',
  'An uppercase letter (A-Z)': 'Isang malaking titik (A-Z)',
  'A lowercase letter (a-z)': 'Isang maliit na titik (a-z)',
  'A number (0-9)': 'Isang numero (0-9)',
  'A special character (e.g. ! @ # \$)': 'Isang espesyal na character (hal. ! @ # \$)',

  // Help and Guide: the lessons (guide/data/guide_lessons.dart). A button has
  // its Filipino name first and the English one in brackets, because the
  // pictures show the app in English.
  'Getting started': 'Pagsisimula',
  'Complete your profile': 'Kumpletuhin ang profile mo',
  'Open **Profile**, tap the gear for **Account Settings**, then tap your name.':
      'Buksan ang **Profile**, i-tap ang gear para sa **Account Settings**, saka i-tap ang pangalan mo.',
  'Check that your contact number and address are filled in. You need both before you can list or make an offer.':
      'Tiyaking may laman ang contact number at address mo. Kailangan ang dalawang ito bago ka makapag-list o makapag-alok.',
  'Add a photo and a short bio, so people know who they are dealing with.':
      'Maglagay ng larawan at maikling bio, para makilala ka ng mga makakatransaksyon mo.',
  'Your number stays hidden from other people unless you turn on Show Contact Number.':
      'Nakatago sa iba ang number mo maliban kung i-on mo ang Ipakita ang Contact Number (Show Contact Number).',
  'Edit profile screen': 'Screen ng pag-edit ng profile',
  'List your harvest': 'I-list ang ani mo',
  'Tap the **+** at the bottom of the screen.': 'I-tap ang **+** sa ibaba ng screen.',
  'Add clear photos. You can add up to 10, and the first one is the cover.':
      'Magdagdag ng malinaw na larawan. Hanggang 10 ang puwede, at ang una ang magiging cover.',
  'Choose the category, quality and farming method, and give it a title.':
      'Piliin ang kategorya, kalidad at paraan ng pagsasaka, at lagyan ng pamagat.',
  'Set your price, the unit and how much you have.':
      'Ilagay ang presyo, ang unit at kung gaano karami ang mayroon ka.',
  'Pick how you can hand it over, then tap **List It!**':
      'Piliin kung paano mo ito maiaabot, saka i-tap ang **I-post na!** (List It!)',
  'Not harvested yet? Turn on Pre-order and set the date you expect to harvest.':
      'Hindi pa naaani? I-on ang Pre-order at ilagay ang inaasahang petsa ng ani.',
  'Sell your produce form': 'Form ng pagbebenta',
  'Check the market price': 'Tingnan ang presyo sa merkado',
  'Open the **Market** tab and search for your crop.':
      'Buksan ang **Merkado** (Market) at hanapin ang ani mo.',
  'Tap it to see the national average, and the average in each region.':
      'I-tap ito para makita ang karaniwang presyo sa buong bansa at sa bawat rehiyon.',
  'Tap **Map** to look at the prices by place.':
      'I-tap ang **Mapa** (Map) para makita ang presyo bawat lugar.',
  'When you make a listing, the form also shows the market average. Tap Use to fill it in as your price.':
      'Kapag gumagawa ka ng listing, ipinapakita rin ng form ang karaniwang presyo sa merkado. I-tap ang Gamitin (Use) para ito ang maging presyo mo.',
  'Tomato prices by region': 'Presyo ng kamatis bawat rehiyon',
  'Answer an offer': 'Sumagot sa alok',
  'Open **Messages** at the top of Home and choose the chat.':
      'Buksan ang **Mga Mensahe** (Messages) sa itaas ng Home at piliin ang chat.',
  'Read the offer: the price, the quantity and how it will be handed over.':
      'Basahin ang alok: ang presyo, ang dami at kung paano ito iaabot.',
  'Tap **Accept**, or **Counter / Edit** to send back your own terms.':
      'I-tap ang **Tanggapin** (Accept), o ang **Counter / Baguhin** (Counter / Edit) para ipadala ang gusto mong kasunduan.',
  'If it does not work for you, tap **Decline** and pick a reason.':
      'Kung hindi ito bagay sa iyo, i-tap ang **Tanggihan** (Decline) at pumili ng dahilan.',
  'Accepting is final, and the order starts right away.':
      'Pinal na kapag tinanggap, at magsisimula agad ang order.',
  'Chat with an offer on the table': 'Chat na may nakahaing alok',
  'Hand it over': 'Iabot ang ani',
  'Open the order from the chat, or from the Orders tab in your profile.':
      'Buksan ang order mula sa chat, o sa Mga Order (Orders) sa profile mo.',
  '**Bagsakan:** leave the produce at the center, then tap Mark as Dropped Off.':
      '**Bagsakan:** iwan ang produkto sa center, saka i-tap ang Markahang Nadala sa Center (Mark as Dropped Off).',
  '**Courier:** choose the courier, add the tracking number, then tap Mark as Shipped.':
      '**Courier:** piliin ang courier, ilagay ang tracking number, saka i-tap ang Markahang Naipadala (Mark as Shipped).',
  '**At your farm:** pack it, then tap Mark as Ready for Pickup.':
      '**Sa sakahan mo:** ibalot ito, saka i-tap ang Markahang Handa nang Kunin (Mark as Ready for Pickup).',
  'Add photos of how you packed it. The buyer sees them on the order.':
      'Magdagdag ng larawan ng pagkakabalot mo. Makikita ito ng buyer sa order.',
  'Drop off at the center screen': 'Screen ng pagdadala sa center',
  'Put your farm on the map': 'Ilagay sa mapa ang sakahan mo',
  'In **Account Settings**, tap **Farm Location**.':
      'Sa **Account Settings**, i-tap ang **Lokasyon ng Sakahan** (Farm Location).',
  'Fill in the address, then move the map until the pin sits on your farm.':
      'Ilagay ang address, saka igalaw ang mapa hanggang tumapat ang pin sa sakahan mo.',
  'Tap **Save**. Kubo checks each farm before its pin shows on the map.':
      'I-tap ang **I-save** (Save). Sinusuri ng Kubo ang bawat sakahan bago lumabas ang pin nito sa mapa.',
  'Once your farm is verified, you can also offer Pickup at the Farm.':
      'Kapag na-verify na ang sakahan mo, puwede mo na ring ialok ang Kukunin sa Sakahan (Pickup at the Farm).',
  'Farm location screen with a pin on the map': 'Screen ng lokasyon ng sakahan na may pin sa mapa',
  'Buying': 'Pagbili',
  'Find produce near you': 'Maghanap ng ani malapit sa iyo',
  'Browse **Home**, and tap a region to narrow it down.':
      'Tumingin sa **Home**, at i-tap ang rehiyon para paliitin ang hanap.',
  'Tap **Map View** to see what is close to you.':
      'I-tap ang **Mapa** (Map View) para makita ang malapit sa iyo.',
  'Know what you want? **Search** for a crop, a town or a seller.':
      'Alam mo na ang gusto mo? Gamitin ang **Maghanap** (Search) para sa ani, bayan o seller.',
  'Tap the heart to save a listing for later.':
      'I-tap ang puso para i-save ang listing at balikan ito.',
  'Open a listing to see how its price compares with the market average.':
      'Buksan ang isang listing para makita kung mas mataas o mas mababa ang presyo nito sa karaniwan sa merkado.',
  'Map view of listings': 'Mga listing sa mapa',
  'Make an offer': 'Mag-alok',
  'Open a listing and tap **Make Offer**.':
      'Buksan ang isang listing at i-tap ang **Mag-alok** (Make Offer).',
  'Enter your price and how much you want.':
      'Ilagay ang presyo mo at kung gaano karami ang gusto mo.',
  'Choose pickup at a bagsakan center, courier delivery, or pickup at the farm if it is offered.':
      'Piliin kung kukunin sa bagsakan center, ipapadala sa courier, o kukunin sa sakahan kung iniaalok ito.',
  'Tap **Make Offer** to send it. The farmer can accept, or send one back.':
      'I-tap ang **Mag-alok** (Make Offer) para ipadala. Puwede itong tanggapin ng magsasaka, o magpadala siya ng counter-offer.',
  'Want to ask something first? Tap Message on the listing.':
      'May gusto ka munang itanong? I-tap ang Mag-message (Message) sa listing.',
  'Offer form with a price, quantity and pickup center':
      'Form ng alok na may presyo, dami at center na pagkukunan',
  'Get your order': 'Kunin ang order mo',
  'Once the farmer accepts, follow the order from the chat or your profile.':
      'Kapag tinanggap na ng magsasaka, subaybayan ang order sa chat o sa profile mo.',
  'When it is ready, collect it or wait for the courier.':
      'Kapag handa na, kunin ito o hintayin ang courier.',
  'Pay the farmer directly. Kubo does not take payments.':
      'Direktang magbayad sa magsasaka. Hindi tumatanggap ng bayad ang Kubo.',
  'Check the produce, then tap **Order Received**.':
      'Tingnan ang produkto, saka i-tap ang **Natanggap Ko Na** (Order Received).',
  'Tap Order Received only when the produce is in your hands. It closes the deal and cannot be undone.':
      'I-tap lang ang Natanggap Ko Na kapag hawak mo na ang produkto. Isasara nito ang kasunduan at hindi na ito maibabalik.',
  'Order ready for pickup at a bagsakan center': 'Order na handa nang kunin sa bagsakan center',
  'Leave a review': 'Mag-iwan ng review',
  'After you receive the order, tap **Write a Review**.':
      'Kapag natanggap mo na ang order, i-tap ang **Sumulat ng Review** (Write a Review).',
  'Choose the stars, and tap what went well.':
      'Piliin ang mga bituin, at i-tap ang mga naging maayos.',
  'Add a few words or photos, then tap **Submit Review**.':
      'Magdagdag ng ilang salita o larawan, saka i-tap ang **Ipadala ang Review** (Submit Review).',
  'The farmer can review you too. Good reviews help both of you with the next deal.':
      'Puwede ka ring i-review ng magsasaka. Makakatulong sa inyong dalawa ang magagandang review sa susunod na kasunduan.',
  'Rate your deal screen': 'Screen ng pag-rate sa kasunduan',

  // Default texts of shared widgets
  'What you changed on this screen has not been saved.':
      'Hindi pa nase-save ang binago mo sa screen na ito.',
  'More options': 'Iba pang opsyon',

  // Pickup at the farm: listing form, offer picker, order and handover
  'Pickup at the farm': 'Kukunin sa sakahan',
  'Pickup at the Farm': 'Kukunin sa Sakahan',
  'Buyers collect it at your farm. Before a deal they only see your town.':
      'Kukunin ito ng mga buyer sa sakahan mo. Bago ang deal, bayan mo lang ang makikita nila.',
  'Available once Kubo checks your farm location': 'Magagamit kapag nasuri na ng Kubo ang lokasyon ng sakahan mo',
  'Add your farm location and have Kubo check it first':
      'Idagdag muna ang lokasyon ng sakahan mo at hintaying masuri ito ng Kubo',
  'Add Farm Location': 'Idagdag ang Lokasyon ng Sakahan',
  'Update Farm Location': 'I-update ang Lokasyon ng Sakahan',
  'Pick it up at the farm near {town}. The exact place is shared once the deal is made.':
      'Kunin ito sa sakahan malapit sa {town}. Ibibigay ang eksaktong lugar kapag may deal na.',
  'Buyers will see this once Kubo checks your farm location.':
      'Makikita ito ng mga buyer kapag nasuri na ng Kubo ang lokasyon ng sakahan mo.',
  "The seller's farm": 'Sakahan ng seller',
  'Farm near {town}': 'Sakahan malapit sa {town}',
  'You collect it at the farm. The exact place is shared once the deal is made.':
      'Ikaw ang kukuha nito sa sakahan. Ibibigay ang eksaktong lugar kapag may deal na.',
  'The buyer collects it at your farm. They get its exact place once the deal is made.':
      'Kukunin ito ng buyer sa sakahan mo. Makukuha nila ang eksaktong lugar kapag may deal na.',
  'Ready at the Farm': 'Handa na sa Sakahan',
  'Show how it was packed for pickup. {buyerName} sees it on the order.':
      'Ipakita kung paano ito inimpake para kunin. Makikita ito ni {buyerName} sa order.',
  'Mark as Ready for Pickup': 'Markahang Handa nang Kunin',
  'Your farm': 'Sakahan mo',
  'Landmark: {landmark}': 'Landmark: {landmark}',
  'Mark it once the produce is packed and ready. {buyerName} is told they can pick it up at your farm.':
      'Markahan ito kapag naimpake at handa na ang ani. Sasabihan si {buyerName} na puwede na itong kunin sa sakahan mo.',
  'Map link copied. Paste it in your maps app.': 'Nakopya ang link ng mapa. I-paste ito sa maps app mo.',
  'Copy Map Link': 'Kopyahin ang Link ng Mapa',
  'Open in Maps': 'Buksan sa Mapa',
  'Could not open a maps app, so the map link was copied instead.':
      'Hindi mabuksan ang maps app, kaya kinopya na lang ang link ng mapa.',
  "{name}'s farm": 'Sakahan ni {name}',
  'No longer available': 'Hindi na available',
  'Landmark': 'Landmark',
  'Ready': 'Handa na',
  'Photos When Ready': 'Mga Larawan Noong Handa Na',
  'Once it is packed and ready at your farm, mark it here.':
      'Kapag naimpake at handa na ito sa sakahan mo, markahan ito dito.',
};

/// What the server answers when it refuses something, and the details it
/// writes on an offer. Its values are filled in by then, so a `{placeholder}`
/// matches any text; the first entry that fits is used, longer ones first.
const Map<String, String> serverFilipino = <String, String>{
  // Requests and sign-in
  'Too many requests. Please wait a moment and try again.':
      'Masyadong maraming request. Maghintay sandali at subukan ulit.',
  'Too many sign-in attempts. Please wait 15 minutes and try again.':
      'Masyadong maraming beses nang sinubukang mag-sign in. Maghintay ng 15 minuto at subukan ulit.',
  'Too many wrong passwords. Please wait 15 minutes and try again.':
      'Masyadong maraming maling password. Maghintay ng 15 minuto at subukan ulit.',
  'Too many accounts created from this network. Please try again later.':
      'Masyadong maraming account ang ginawa mula sa network na ito. Subukan ulit mamaya.',
  'Too many sign-up attempts with emails that already have an account. Please try again later.':
      'Masyadong maraming beses nang sinubukang gumawa ng account gamit ang email na may account na. Subukan ulit mamaya.',
  'Too many password reset attempts. Please wait an hour and try again.':
      'Masyadong maraming beses nang sinubukang palitan ang password. Maghintay ng isang oras at subukan ulit.',
  'Too many uploads. Please wait a while and try again.':
      'Masyadong maraming upload. Maghintay muna at subukan ulit.',
  'The server is busy with other uploads. Please try again in a moment.':
      'Abala ang server sa ibang upload. Subukan ulit maya-maya.',
  'The server is busy. Please try again in a moment.': 'Abala ang server. Subukan ulit maya-maya.',
  'Internal server error': 'May problema sa server. Subukan ulit mamaya.',
  'One of the fields is too long': 'May field na masyadong mahaba ang laman',
  'There is no Kubo account with that email. Check the spelling, or create an account.':
      'Walang Kubo account na may ganitong email. Tingnan kung tama ang spelling, o gumawa ng account.',
  'This account signs in with Google. Tap Continue with Google, or set a password with Forgot password.':
      'Sa Google nagsa-sign in ang account na ito. I-tap ang Magpatuloy gamit ang Google, o gumawa ng password sa Nakalimutan ang password.',
  'Wrong password. Try again, or tap Forgot password.':
      'Mali ang password. Subukan ulit, o i-tap ang Nakalimutan ang password.',
  'All account and address fields are required':
      'Kailangan ang lahat ng detalye ng account at address',
  'Contact number must be a 10-digit mobile number after +63':
      'Dapat 10-digit na mobile number pagkatapos ng +63 ang contact number',
  'Account fields exceed their allowed length': 'Masyadong mahaba ang ilang detalye ng account',
  'An account with this email already exists': 'May account na gamit ang email na ito',
  'An account with this email already exists. Log in with your email and password.':
      'May account na gamit ang email na ito. Mag-log in gamit ang email at password mo.',
  'Please agree to the Terms of Service and Privacy Policy to create an account':
      'Sumang-ayon sa Terms of Service at Privacy Policy para makagawa ng account',
  'To create your Kubo account, please agree to the Terms of Service and Privacy Policy.':
      'Para makagawa ng Kubo account, sumang-ayon sa Terms of Service at Privacy Policy.',
  'The Terms or Privacy Policy changed again. Please review the latest version.':
      'Nagbago ulit ang Terms o Privacy Policy. Basahin ang pinakabagong bersyon.',
  'Google sign-in could not be verified. Please try again.':
      'Hindi makumpirma ang Google sign-in. Subukan ulit.',
  'Google sign-in is not available right now': 'Hindi available ang Google sign-in ngayon',
  'Could not finish signing in with Google. Please try again.':
      'Hindi natapos ang pag-sign in gamit ang Google. Subukan ulit.',
  'This Google account email is too long for Kubo. Sign up with email instead.':
      'Masyadong mahaba para sa Kubo ang email ng Google account na ito. Mag-sign up na lang gamit ang email.',
  'This email is already linked to a different Google account. Log in with your email and password.':
      'Naka-link na ang email na ito sa ibang Google account. Mag-log in gamit ang email at password mo.',
  'Your Google account email is not verified. Verify it with Google, or sign up with email instead.':
      'Hindi pa beripikado ang email ng Google account mo. I-verify ito sa Google, o mag-sign up na lang gamit ang email.',
  'Your session has expired. Please log in again.':
      'Nag-expire na ang session mo. Mag-log in ulit.',
  'Only administrators can do this': 'Mga administrator lang ang puwedeng gumawa nito',

  // Passwords
  'Password reset is not available right now':
      'Hindi available ngayon ang pagpapalit ng nakalimutang password',
  'Enter the email of your Kubo account': 'Ilagay ang email ng Kubo account mo',
  'We could not send your code. Please try again in a few minutes, or continue with Google.':
      'Hindi namin naipadala ang code mo. Subukan ulit pagkalipas ng ilang minuto, o magpatuloy gamit ang Google.',
  'Too many codes were sent. Please try again in an hour, or continue with Google.':
      'Masyadong maraming code ang naipadala. Subukan ulit pagkalipas ng isang oras, o magpatuloy gamit ang Google.',
  'Please update Kubo to create an account with your email, or continue with Google':
      'Paki-update ang Kubo para makagawa ng account gamit ang email mo, o magpatuloy gamit ang Google',
  'Enter a valid email address': 'Maglagay ng tamang email address',
  'That code is wrong or has expired. Check your newest email from Kubo, or ask for a new code.':
      'Mali o expired na ang code. Tingnan ang pinakabagong email mula sa Kubo, o humingi ng bagong code.',
  'Password updated successfully': 'Na-update na ang password',
  'Current password is incorrect': 'Mali ang kasalukuyang password',
  'Password is incorrect': 'Mali ang password',
  'You can only change your own password': 'Sarili mong password lang ang puwede mong palitan',
  'Password must be at most {max} characters': 'Hanggang {max} character lang ang password',
  'New password must be at most {max} characters':
      'Hanggang {max} character lang ang bagong password',
  'Password must have {first}, {second}, {third}, {fourth} and {fifth}':
      'Kailangan ng password ng {first}, {second}, {third}, {fourth} at {fifth}',
  'Password must have {first}, {second}, {third} and {fourth}':
      'Kailangan ng password ng {first}, {second}, {third} at {fourth}',
  'Password must have {first}, {second} and {third}':
      'Kailangan ng password ng {first}, {second} at {third}',
  'Password must have {first} and {second}': 'Kailangan ng password ng {first} at {second}',
  'Password must have {rules}': 'Kailangan ng password ng {rules}',
  'New password must have {first}, {second}, {third}, {fourth} and {fifth}':
      'Kailangan ng bagong password ng {first}, {second}, {third}, {fourth} at {fifth}',
  'New password must have {first}, {second}, {third} and {fourth}':
      'Kailangan ng bagong password ng {first}, {second}, {third} at {fourth}',
  'New password must have {first}, {second} and {third}':
      'Kailangan ng bagong password ng {first}, {second} at {third}',
  'New password must have {first} and {second}':
      'Kailangan ng bagong password ng {first} at {second}',
  'New password must have {rules}': 'Kailangan ng bagong password ng {rules}',
  'at least {min} characters': 'hindi bababa sa {min} character',
  'an uppercase letter': 'isang malaking titik',
  'a lowercase letter': 'isang maliit na titik',
  'a number': 'isang numero',
  'a special character (e.g. ! @ # \$)': 'isang espesyal na character (hal. ! @ # \$)',

  // Account and profile
  'User not found': 'Hindi nahanap ang user',
  'Invalid user ID format': 'Hindi wastong user ID',
  'Invalid user or address ID': 'Hindi wastong user o address ID',
  'Address not found': 'Hindi nahanap ang address',
  'Address updated successfully': 'Na-update na ang address',
  'Failed to update address': 'Hindi na-update ang address',
  'Failed to set farm address': 'Hindi na-save ang address ng bukid',
  'ZIP code must contain exactly 4 digits': 'Dapat 4 na numero ang ZIP code',
  'You can only change your own address': 'Sarili mong address lang ang puwede mong palitan',
  'You can only change your own farm address':
      'Sarili mong address ng bukid lang ang puwede mong palitan',
  'You can only change your own profile': 'Sarili mong profile lang ang puwede mong palitan',
  'Name and contact number are required': 'Kailangan ang pangalan at contact number',
  'Profile fields exceed their allowed length': 'Masyadong mahaba ang ilang detalye ng profile',
  'You cannot follow yourself': 'Hindi mo puwedeng i-follow ang sarili mo',
  '{name} turned off their followers list.': 'Ini-off ni {name} ang listahan ng followers niya.',
  '{name} turned off their following list.':
      'Ini-off ni {name} ang listahan ng mga fina-follow niya.',
  'Type DELETE to confirm': 'I-type ang DELETE para kumpirmahin',
  'You have orders still in progress. Finish or cancel them before deleting your account.':
      'May mga inaasikaso ka pang order. Tapusin o kanselahin muna ang mga ito bago burahin ang account mo.',
  'Your account has been deleted.': 'Nabura na ang account mo.',
  'This account is no longer available.': 'Hindi na available ang account na ito.',
  'The other person has deleted their Kubo account, so this deal cannot go ahead.':
      'Binura na ng kausap mo ang Kubo account niya, kaya hindi na matutuloy ang kasunduang ito.',

  // Photos and videos
  'A profile photo is required': 'Kailangan ang larawan sa profile',
  'Choose one profile photo': 'Pumili ng isang larawan sa profile',
  'Profile photo must be 5 MB or smaller': 'Hanggang 5 MB lang ang larawan sa profile',
  'Each photo must be 8 MB or smaller': 'Hanggang 8 MB lang ang bawat larawan',
  'Photos must be 8 MB or smaller, and videos 10 MB':
      'Hanggang 8 MB lang ang larawan, at 10 MB ang video',
  'Each photo must be {size} or smaller': 'Hanggang {size} lang ang bawat larawan',
  'Videos must be {size} or smaller': 'Hanggang {size} lang ang video',
  'Photos must be JPG, PNG, or WebP': 'Dapat JPG, PNG, o WebP ang larawan',
  'Send one photo or video at a time':
      'Isang larawan o video lang ang ipadala sa bawat pagkakataon',
  'Add a JPG, PNG, or WebP photo': 'Magdagdag ng larawang JPG, PNG, o WebP',
  'Add a JPG, PNG, or WebP photo, or an MP4, MOV, or WebM video':
      'Magdagdag ng larawang JPG, PNG, o WebP, o video na MP4, MOV, o WebM',
  'This photo could not be read. Please choose another one.':
      'Hindi mabasa ang larawang ito. Pumili ng iba.',
  'This photo is too large. Please choose a smaller one.':
      'Masyadong malaki ang larawang ito. Pumili ng mas maliit.',
  'Upload the photo again, then send it': 'I-upload ulit ang larawan, saka ipadala',
  'One of the photos was not uploaded. Please add it again.':
      'May larawang hindi na-upload. Idagdag ito ulit.',

  // Listings
  'Listing not found': 'Hindi nahanap ang listing',
  'Invalid listing id': 'Hindi wastong listing ID',
  'Add at least one photo': 'Magdagdag ng kahit isang larawan',
  'A listing can have up to {max} photos':
      'Hanggang {max} larawan lang ang puwede sa isang listing',
  'Choose a category': 'Pumili ng kategorya',
  'Choose a farming method': 'Pumili ng paraan ng pagsasaka',
  'Choose a quality grade': 'Pumili ng kalidad',
  'Choose a unit': 'Pumili ng unit',
  'Enter a listing title': 'Ilagay ang pamagat ng listing',
  'Listing title must be 100 characters or fewer':
      'Hanggang 100 character lang ang pamagat ng listing',
  'Description must be text': 'Dapat teksto ang paglalarawan',
  'Description must be {max} characters or fewer': 'Hanggang {max} character lang ang paglalarawan',
  'Enter a price above zero': 'Dapat higit sa zero ang presyo',
  'Available quantity cannot be negative': 'Hindi puwedeng mas mababa sa zero ang dami',
  'Harvest date must be a valid date': 'Dapat wasto ang petsa ng ani',
  'Enter how much you have to sell': 'Ilagay kung gaano karami ang ibebenta mo',
  'Please choose a deal method': 'Pumili ng paraan ng pag-abot',
  'Pre-orders need an expected harvest date': 'Kailangan ng inaasahang petsa ng ani ang pre-order',
  'Expected harvest date cannot be in the past':
      'Hindi puwedeng nakalipas na ang inaasahang petsa ng ani',
  'Harvest date is in the future. Turn on pre-order to list a crop before harvest.':
      'Hindi pa dumarating ang petsa ng ani. I-on ang pre-order para i-list ang produkto bago ito anihin.',
  'Unable to create listing': 'Hindi nagawa ang listing',
  'Unable to update listing': 'Hindi na-update ang listing',
  'Add stock before marking this listing as available':
      'Magdagdag muna ng dami bago markahang available ang listing na ito',
  'Only the seller can change this listing':
      'Ang seller lang ang puwedeng magbago ng listing na ito',
  'This listing is no longer available': 'Hindi na available ang listing na ito',
  'This listing is no longer available.': 'Hindi na available ang listing na ito.',
  'This listing has been removed': 'Inalis na ang listing na ito',
  'This listing just changed. Refresh and try again.':
      'Kababago lang ng listing na ito. I-refresh at subukan ulit.',
  'One of the bagsakan centers was not found': 'May bagsakan center na hindi nahanap',
  'One of the couriers is not one Kubo works with': 'May courier na hindi katuwang ng Kubo',

  // Messages and offers
  'Conversation not found': 'Hindi nahanap ang usapan',
  'Invalid conversation id': 'Hindi wastong ID ng usapan',
  'Messages are limited to 2000 characters': 'Hanggang 2000 character lang ang mensahe',
  'You are not part of this conversation': 'Hindi ka kasali sa usapang ito',
  'You cannot message yourself about your own listing':
      'Hindi mo puwedeng i-message ang sarili mo tungkol sa sarili mong listing',
  'Offer not found': 'Hindi nahanap ang alok',
  'You are not part of this offer': 'Hindi ka kasali sa alok na ito',
  'You already have an open offer on this listing': 'May bukas ka nang alok sa listing na ito',
  'This listing is no longer on Kubo': 'Wala na sa Kubo ang listing na ito',
  'This profile is no longer on Kubo': 'Wala na sa Kubo ang profile na ito',
  'This link does not work': 'Hindi gumagana ang link na ito',
  'You already have an order on this listing. You can make a new offer once you have received it or it is cancelled.':
      'May order ka na sa listing na ito. Puwede kang mag-alok ulit kapag natanggap mo na ito o na-cancel.',
  'You already have an accepted offer on this listing. Arrange pickup or delivery for it, or cancel it, before making another.':
      'May tinanggap ka nang alok sa listing na ito. Ayusin muna ang pickup o delivery nito, o i-cancel ito, bago mag-alok ulit.',
  'You cannot make an offer on your own listing':
      'Hindi ka puwedeng mag-alok sa sarili mong listing',
  'This offer was just updated. Refresh to see the latest.':
      'Kaka-update lang ng alok na ito. I-refresh para makita ang pinakabago.',
  'This offer is yours to accept, counter or decline, not withdraw':
      'Puwede mong tanggapin, i-counter o tanggihan ang alok na ito, pero hindi bawiin',
  'This offer has not been accepted yet. Decline it instead.':
      'Hindi pa tinatanggap ang alok na ito. Tanggihan na lang ito.',
  'This offer has already been ordered': 'May order na para sa alok na ito',
  'This offer was already {status}': 'Ang alok na ito ay {status} na',
  'accepted': 'tinanggap',
  'declined': 'tinanggihan',
  'cancelled': 'kinansela',
  'withdrawn': 'binawi',
  'This deal was just cancelled': 'Kakakansela lang ng kasunduang ito',
  'This deal already has an order. Cancel the order instead.':
      'May order na ang kasunduang ito. Ang order na lang ang kanselahin.',
  'This listing has been removed, so the offer can no longer be accepted':
      'Inalis na ang listing na ito, kaya hindi na matatanggap ang alok',
  'Nothing is left on this listing, so the offer can no longer be accepted':
      'Ubos na ang nasa listing na ito, kaya hindi na matatanggap ang alok',
  'Only {left} left on this listing. Counter with a smaller quantity instead.':
      '{left} na lang ang natitira sa listing na ito. Mag-counter na lang ng mas kaunting dami.',
  'Only {left} left on this listing': '{left} na lang ang natitira sa listing na ito',
  'Only {left} available': '{left} lang ang available',
  'You have used all {limit} withdrawals on this listing. The other side can still accept or decline your offer.':
      'Nagamit mo na ang lahat ng {limit} pagbawi sa listing na ito. Puwede pa ring tanggapin o tanggihan ng kausap mo ang alok mo.',
  'You have used all {limit} withdrawal on this listing. The other side can still accept or decline your offer.':
      'Nagamit mo na ang {limit} pagbawi sa listing na ito. Puwede pa ring tanggapin o tanggihan ng kausap mo ang alok mo.',
  'Choose pickup at a bagsakan center or courier delivery':
      'Pumili ng pickup sa bagsakan center o courier delivery',
  'Pick a bagsakan center for pickup': 'Pumili ng bagsakan center para sa pickup',
  'Bagsakan center not found': 'Hindi nahanap ang bagsakan center',
  'Choose a courier Kubo works with': 'Pumili ng courier na katuwang ng Kubo',
  'This seller does not offer bagsakan center pickup for this listing':
      'Walang pickup sa bagsakan center ang seller para sa listing na ito',
  'This seller does not offer courier delivery for this listing':
      'Walang courier delivery ang seller para sa listing na ito',
  '{center} is not serviceable in the seller\'s area. Pick one of the centers the seller supports.':
      'Hindi abot ng seller ang {center}. Pumili sa mga center na pinagdadalhan ng seller.',
  '{courier} is not available in the seller\'s area. Pick one of the couriers the seller can book.':
      'Walang {courier} sa lugar ng seller. Pumili sa mga courier na kayang i-book ng seller.',

  // How an offer is handed over
  'Pickup at a bagsakan center': 'Pickup sa isang bagsakan center',
  'Pickup at {center}': 'Pickup sa {center}',

  // Orders
  'Order not found': 'Hindi nahanap ang order',
  'Invalid order id': 'Hindi wastong order ID',
  'You are not part of this order': 'Hindi ka kasali sa order na ito',
  'Only an accepted offer can be ordered': 'Tinanggap na alok lang ang puwedeng i-order',
  'Only the buyer can place this order': 'Ang buyer lang ang puwedeng mag-order nito',
  'Only the buyer can confirm receipt': 'Ang buyer lang ang puwedeng magkumpirma na natanggap ito',
  'Only the seller can add handover photos':
      'Ang seller lang ang puwedeng magdagdag ng larawan ng pag-abot',
  'Only the seller can mark an order as on its way':
      'Ang seller lang ang puwedeng magmarka na papunta na ang order',
  'An order can have up to {max} handover photos':
      'Hanggang {max} larawan ng pag-abot lang ang puwede sa isang order',
  'Choose the courier this order is going with': 'Piliin ang courier na magdadala ng order na ito',
  'Choose one of the couriers Kubo works with: {couriers}':
      'Pumili sa mga courier na katuwang ng Kubo: {couriers}',
  'The deal closes once the buyer has confirmed receipt':
      'Matatapos ang kasunduan kapag kinumpirma ng buyer na natanggap na niya ito',
  'Waiting for the seller to respond': 'Hinihintay ang sagot ng seller',
  'Waiting for the buyer to respond': 'Hinihintay ang sagot ng buyer',
  'Offers cannot be withdrawn. The other side can still accept or decline it.':
      'Hindi puwedeng bawiin ang mga alok. Puwede pa rin itong tanggapin o tanggihan ng kausap mo.',
  'Bagsakan center pickup is turned off on this listing. Counter with courier delivery instead.':
      'Naka-off ang pickup sa bagsakan center sa listing na ito. Mag-counter na lang gamit ang courier delivery.',
  'Courier delivery is turned off on this listing. Counter with bagsakan center pickup instead.':
      'Naka-off ang courier delivery sa listing na ito. Mag-counter na lang gamit ang pickup sa bagsakan center.',
  'The seller has not marked this order as on its way yet':
      'Hindi pa minamarkahan ng seller na papunta na ang order na ito',
  'This order was already handed over. Its courier can no longer be changed.':
      'Naibigay na ang order na ito. Hindi na mapapalitan ang courier nito.',
  'This order was just updated. Refresh to see its status.':
      'Kaka-update lang ng order na ito. I-refresh para makita ang status.',
  'This order is already {status}': 'Ang order na ito ay {status} na',
  'An order that is {status} can no longer be cancelled':
      'Hindi na makakansela ang order na {status} na',
  'pending': 'inaasikaso',
  'in transit': 'papunta',
  'delivered': 'natanggap',

  // Reviews, reports and notifications
  'You can leave a review once the order has been received':
      'Makakapag-review ka kapag natanggap na ang order',
  'You already reviewed this order': 'Na-review mo na ang order na ito',
  'Choose a rating from 1 to 5 stars': 'Pumili ng rating mula 1 hanggang 5 bituin',
  'Reviews must be {max} characters or fewer': 'Hanggang {max} character lang ang review',
  'A review can have up to {max} photos and videos':
      'Hanggang {max} larawan at video lang ang puwede sa isang review',
  'A review can have up to {max} photos': 'Hanggang {max} larawan lang ang puwede sa isang review',
  'One of the tags is not available for this review': 'May tag na hindi puwede sa review na ito',
  'A subject and message are required': 'Kailangan ang paksa at mensahe',
  'The subject or message is too long': 'Masyadong mahaba ang paksa o mensahe',
  'Tell us why you are reporting this.': 'Sabihin kung bakit mo ito nire-report.',
  'Keep the reason under {max} characters.':
      'Panatilihing mas maikli sa {max} character ang dahilan.',
  'You cannot report your own listing.': 'Hindi mo puwedeng i-report ang sarili mong listing.',
  'You cannot report your own profile.': 'Hindi mo puwedeng i-report ang sarili mong profile.',
  'You have already reported this listing. We are looking into it.':
      'Na-report mo na ang listing na ito. Tinitingnan na namin.',
  'You have already reported this profile. We are looking into it.':
      'Na-report mo na ang profile na ito. Tinitingnan na namin.',
  'Notification not found': 'Hindi nahanap ang notification',
  'Invalid notification id': 'Hindi wastong notification ID',

  // Market prices and documents
  'Market not found': 'Hindi nahanap ang palengke',
  'Market product not found': 'Hindi nahanap ang produkto sa merkado',
  'Market prices are loading. Please try again in a minute.':
      'Nilo-load ang mga presyo sa merkado. Subukan ulit pagkalipas ng isang minuto.',
  'Market prices are not available right now.': 'Hindi available ngayon ang mga presyo sa merkado.',
  'No such document': 'Walang ganitong dokumento',
};

/// The lines the server writes into chats and notifications. The titles and
/// first words are also in backend/src/utils/notification-text.ts, for
/// notifications the phone shows while the app is closed.
const Map<String, String> eventFilipino = <String, String>{
  // Offers
  'Offered PHP {terms}, pickup at a bagsakan center':
      'Nag-alok ng PHP {terms}, pickup sa isang bagsakan center',
  'Offered PHP {terms}, pickup at {center}': 'Nag-alok ng PHP {terms}, pickup sa {center}',
  'Offered PHP {terms}': 'Nag-alok ng PHP {terms}',
  'Countered PHP {terms}, pickup at a bagsakan center':
      'Nag-counter-offer ng PHP {terms}, pickup sa isang bagsakan center',
  'Countered PHP {terms}, pickup at {center}':
      'Nag-counter-offer ng PHP {terms}, pickup sa {center}',
  'Countered PHP {terms}': 'Nag-counter-offer ng PHP {terms}',
  'Accepted the offer of PHP {terms}': 'Tinanggap ang alok na PHP {terms}',
  'Declined the offer of PHP {terms} (Selected bagsakan is too far)':
      'Tinanggihan ang alok na PHP {terms} (Masyadong malayo ang napiling bagsakan)',
  'Declined the offer of PHP {terms} (Courier not available in my area)':
      'Tinanggihan ang alok na PHP {terms} (Walang ganitong courier sa lugar ko)',
  'Declined the offer of PHP {terms} (Price too low)':
      'Tinanggihan ang alok na PHP {terms} (Masyadong mababa ang presyo)',
  'Declined the offer of PHP {terms}': 'Tinanggihan ang alok na PHP {terms}',
  'Cancelled the deal for PHP {terms}': 'Kinansela ang kasunduan na PHP {terms}',
  'Withdrew the counter-offer of PHP {terms}. The previous offer of PHP {previous} is back on the table.':
      'Binawi ang counter-offer na PHP {terms}. Balik sa naunang alok na PHP {previous}.',
  'Withdrew the offer of PHP {terms}': 'Binawi ang alok na PHP {terms}',

  // Orders
  'Order #{id} placed: {quantity} for PHP {total}, pickup at a bagsakan center':
      'Naka-order na: Order #{id}, {quantity} sa halagang PHP {total}, pickup sa isang bagsakan center',
  'Order #{id} placed: {quantity} for PHP {total}, pickup at {center}':
      'Naka-order na: Order #{id}, {quantity} sa halagang PHP {total}, pickup sa {center}',
  'Order #{id} placed: {quantity} for PHP {total}, {handover}':
      'Naka-order na: Order #{id}, {quantity} sa halagang PHP {total}, {handover}',
  'Placed order #{id}: {quantity} for PHP {total}, pickup at a bagsakan center':
      'Nag-order: #{id}, {quantity} sa halagang PHP {total}, pickup sa isang bagsakan center',
  'Placed order #{id}: {quantity} for PHP {total}, pickup at {center}':
      'Nag-order: #{id}, {quantity} sa halagang PHP {total}, pickup sa {center}',
  'Placed order #{id}: {quantity} for PHP {total}, {handover}':
      'Nag-order: #{id}, {quantity} sa halagang PHP {total}, {handover}',
  'Order #{id} handed to {courier} (tracking {number}) · {count} photo on the order':
      'Naibigay na ang Order #{id} sa {courier} (tracking {number}) · {count} larawan sa order',
  'Order #{id} handed to {courier} (tracking {number}) · {count} photos on the order':
      'Naibigay na ang Order #{id} sa {courier} (tracking {number}) · {count} larawan sa order',
  'Order #{id} handed to {courier} (tracking {number})':
      'Naibigay na ang Order #{id} sa {courier} (tracking {number})',
  'Order #{id} handed to {courier} · {count} photo on the order':
      'Naibigay na ang Order #{id} sa {courier} · {count} larawan sa order',
  'Order #{id} handed to {courier} · {count} photos on the order':
      'Naibigay na ang Order #{id} sa {courier} · {count} larawan sa order',
  'Order #{id} handed to {courier}': 'Naibigay na ang Order #{id} sa {courier}',
  'Order #{id} is on its way (tracking {number}) · {count} photo on the order':
      'Papunta na ang Order #{id} (tracking {number}) · {count} larawan sa order',
  'Order #{id} is on its way (tracking {number}) · {count} photos on the order':
      'Papunta na ang Order #{id} (tracking {number}) · {count} larawan sa order',
  'Order #{id} is on its way (tracking {number})': 'Papunta na ang Order #{id} (tracking {number})',
  'Order #{id} is on its way · {count} photo on the order':
      'Papunta na ang Order #{id} · {count} larawan sa order',
  'Order #{id} is on its way · {count} photos on the order':
      'Papunta na ang Order #{id} · {count} larawan sa order',
  'Order #{id} is on its way': 'Papunta na ang Order #{id}',
  'Order #{id} is ready for pickup at the bagsakan center · {count} photo on the order':
      'Handa nang kunin ang Order #{id} sa bagsakan center · {count} larawan sa order',
  'Order #{id} is ready for pickup at the bagsakan center · {count} photos on the order':
      'Handa nang kunin ang Order #{id} sa bagsakan center · {count} larawan sa order',
  'Order #{id} is ready for pickup at the bagsakan center':
      'Handa nang kunin ang Order #{id} sa bagsakan center',
  'Order #{id} is ready for pickup at {center} · {count} photo on the order':
      'Handa nang kunin ang Order #{id} sa {center} · {count} larawan sa order',
  'Order #{id} is ready for pickup at {center} · {count} photos on the order':
      'Handa nang kunin ang Order #{id} sa {center} · {count} larawan sa order',
  'Order #{id} is ready for pickup at {center}': 'Handa nang kunin ang Order #{id} sa {center}',
  'Cancelled order #{id}': 'Kinansela ang order #{id}',
  'Picked up order #{id}': 'Nakuha na ang order #{id}',
  'Received order #{id}': 'Natanggap na ang order #{id}',

  // Photos and reviews
  'Sent a photo': 'Nagpadala ng larawan',
  'Sent a video': 'Nagpadala ng video',
  '{name} rated you {stars} star: "{review}"':
      'Binigyan ka ni {name} ng {stars} bituin: "{review}"',
  '{name} rated you {stars} stars: "{review}"':
      'Binigyan ka ni {name} ng {stars} bituin: "{review}"',
  '{name} rated you {stars} star': 'Binigyan ka ni {name} ng {stars} bituin',
  '{name} rated you {stars} stars': 'Binigyan ka ni {name} ng {stars} bituin',

};
