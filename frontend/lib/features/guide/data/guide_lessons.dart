/// The lessons of Help and Guide, the same as on the Kubo site's Guide page
/// (kubo-site/guide.html) without the two that come before signing in. The
/// texts are English and go through `tr` when shown; `**` marks bold.
///
/// The pictures are the app's own screens with made-up people, listings and
/// prices (640 x 1385, WebP). When a screen changes, replace its picture
/// here and in the site's assets/screens/.
class GuideLesson {
  const GuideLesson({
    required this.title,
    required this.steps,
    required this.tip,
    required this.screen,
    required this.screenLabel,
  });

  final String title;
  final List<String> steps;
  final String tip;

  /// File name in assets/images/guide/, without `.webp`.
  final String screen;

  /// What the picture shows, for screen readers.
  final String screenLabel;

  String get screenAsset => 'assets/images/guide/$screen.webp';
}

class GuideGroup {
  const GuideGroup(this.title, this.lessons);

  final String title;
  final List<GuideLesson> lessons;
}

const guideGroups = <GuideGroup>[
  GuideGroup('Getting started', [
    GuideLesson(
      title: 'Complete your profile',
      steps: [
        'Open **Profile**, tap the gear for **Account Settings**, then tap your name.',
        'Check that your contact number and address are filled in. You need both before you can list or make an offer.',
        'Add a photo and a short bio, so people know who they are dealing with.',
      ],
      tip: 'Your number stays hidden from other people unless you turn on Show Contact Number.',
      screen: 'edit-profile',
      screenLabel: 'Edit profile screen',
    ),
  ]),
  GuideGroup('Selling', [
    GuideLesson(
      title: 'List your harvest',
      steps: [
        'Tap the **+** at the bottom of the screen.',
        'Add clear photos. You can add up to 10, and the first one is the cover.',
        'Choose the category, quality and farming method, and give it a title.',
        'Set your price, the unit and how much you have.',
        'Pick how you can hand it over, then tap **List It!**',
      ],
      tip: 'Not harvested yet? Turn on Pre-order and set the date you expect to harvest.',
      screen: 'create',
      screenLabel: 'Sell your produce form',
    ),
    GuideLesson(
      title: 'Check the market price',
      steps: [
        'Open the **Market** tab and search for your crop.',
        'Tap it to see the national average, and the average in each region.',
        'Tap **Map** to look at the prices by place.',
      ],
      tip: 'When you make a listing, the form also shows the market average. Tap Use to fill it in as your price.',
      screen: 'price',
      screenLabel: 'Tomato prices by region',
    ),
    GuideLesson(
      title: 'Answer an offer',
      steps: [
        'Open **Messages** at the top of Home and choose the chat.',
        'Read the offer: the price, the quantity and how it will be handed over.',
        'Tap **Accept**, or **Counter / Edit** to send back your own terms.',
        'If it does not work for you, tap **Decline** and pick a reason.',
      ],
      tip: 'Accepting is final, and the order starts right away.',
      screen: 'chat',
      screenLabel: 'Chat with an offer on the table',
    ),
    GuideLesson(
      title: 'Hand it over',
      steps: [
        'Open the order from the chat, or from the Orders tab in your profile.',
        '**Bagsakan:** leave the produce at the center, then tap Mark as Dropped Off.',
        '**Courier:** choose the courier, add the tracking number, then tap Mark as Shipped.',
        '**At your farm:** pack it, then tap Mark as Ready for Pickup.',
      ],
      tip: 'Add photos of how you packed it. The buyer sees them on the order.',
      screen: 'handover',
      screenLabel: 'Drop off at the center screen',
    ),
    GuideLesson(
      title: 'Put your farm on the map',
      steps: [
        'In **Account Settings**, tap **Farm Location**.',
        'Fill in the address, then move the map until the pin sits on your farm.',
        'Tap **Save**. Kubo checks each farm before its pin shows on the map.',
      ],
      tip: 'Once your farm is verified, you can also offer Pickup at the Farm.',
      screen: 'farm-location',
      screenLabel: 'Farm location screen with a pin on the map',
    ),
  ]),
  GuideGroup('Buying', [
    GuideLesson(
      title: 'Find produce near you',
      steps: [
        'Browse **Home**, and tap a region to narrow it down.',
        'Tap **Map View** to see what is close to you.',
        'Know what you want? **Search** for a crop, a town or a seller.',
        'Tap the heart to save a listing for later.',
      ],
      tip: 'Open a listing to see how its price compares with the market average.',
      screen: 'map',
      screenLabel: 'Map view of listings',
    ),
    GuideLesson(
      title: 'Make an offer',
      steps: [
        'Open a listing and tap **Make Offer**.',
        'Enter your price and how much you want.',
        'Choose pickup at a bagsakan center, courier delivery, or pickup at the farm if it is offered.',
        'Tap **Make Offer** to send it. The farmer can accept, or send one back.',
      ],
      tip: 'Want to ask something first? Tap Message on the listing.',
      screen: 'offer',
      screenLabel: 'Offer form with a price, quantity and pickup center',
    ),
    GuideLesson(
      title: 'Get your order',
      steps: [
        'Once the farmer accepts, follow the order from the chat or your profile.',
        'When it is ready, collect it or wait for the courier.',
        'Pay the farmer directly. Kubo does not take payments.',
        'Check the produce, then tap **Order Received**.',
      ],
      tip: 'Tap Order Received only when the produce is in your hands. It closes the deal and cannot be undone.',
      screen: 'order',
      screenLabel: 'Order ready for pickup at a bagsakan center',
    ),
    GuideLesson(
      title: 'Leave a review',
      steps: [
        'After you receive the order, tap **Write a Review**.',
        'Choose the stars, and tap what went well.',
        'Add a few words or photos, then tap **Submit Review**.',
      ],
      tip: 'The farmer can review you too. Good reviews help both of you with the next deal.',
      screen: 'review',
      screenLabel: 'Rate your deal screen',
    ),
  ]),
];
