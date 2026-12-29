import { useEffect, useState, type ReactNode } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { Mail, MapPin, MessageCircle, Moon, Phone as PhoneIcon, Sun } from 'lucide-react';
import { ANDROID_PACKAGE, APP_STORE, CITY, EMAIL, PHONE, PHONE_LINK, PLANS, PLAY_STORE, PUBLISHED, SITE, WHATSAPP, rupees } from './config';
import { FAQS } from './pages';
import { Cover, Faqs, Intro, Next, Phone, Photo, PlanPicker, Qr, SampleNote, Stores } from './ui';
import ContactForm from './ContactForm';

const MEALS = [
  { name: 'Student Thali', photo: 'student', short: 'The everyday one, and usually the lowest price.', long: 'The everyday thali. At most kitchens it is the lowest-priced of the three, which makes it the easy pick if tiffin is your daily food for the whole month.', suits: 'Students, PGs and hostels' },
  { name: 'Office Thali', photo: 'office', short: 'A fuller plate for the working day.', long: 'A fuller plate for the working day. Have it sent to your office at lunch, or home for dinner when you don’t want to start cooking at eight.', suits: 'Office lunches and family dinners' },
  { name: 'Healthy Thali', photo: 'healthy', short: 'The lighter, low-oil choice.', long: 'The lighter, low-oil choice. Every kitchen builds it differently, so open its page in the app and read what is on the plate.', suits: 'Anyone eating lighter' },
];
const alt = (name: string) => `Example of a ${name.toLowerCase()}`;
const pick = (...qs: string[]) => qs.map((q) => FAQS.find((f) => f.q === q)!);

const STEPS = [
  ['sign-in', 'Sign in with your number', 'We text you a 6-digit code. There is no password.', 'Sign-in screen asking for a mobile number'],
  ['location', 'Set your address', 'Use your location, search, or pick a saved address.', 'Delivery location screen with a map and saved addresses'],
  ['kitchens', 'Pick a kitchen', 'You only see kitchens that deliver to that address.', 'List of nearby kitchens with distance, rating and price'],
  ['thali', 'Choose your thali', 'Student, Office or Healthy, with what’s on the plate.', 'Choosing between Student, Office and Healthy Thali'],
  ['plan', 'Choose a plan', 'One meal, a week or a month. Once or twice a day.', 'List of weekly and monthly plans with prices'],
  ['confirm', 'Check and order', 'See the full total first. Pay in cash or by UPI.', 'Review screen with address, kitchen, meal, plan and total'],
] as const;

/** One phone beside the list on wide screens; a row to swipe on phones. */
function Steps() {
  const [on, setOn] = useState(0);
  return (
    <ol className="steps">
      {STEPS.map(([screen, title, text, a], i) => (
        <li key={screen} className={i === on ? 'on' : ''}>
          <h3><button type="button" aria-pressed={i === on} onClick={() => setOn(i)}><span aria-hidden>{i + 1}</span>{title}</button></h3>
          <p>{text}</p>
          <Phone screen={screen} alt={`TIFBOX app: ${a}`} />
        </li>
      ))}
    </ol>
  );
}

const SLOTS = [
  { name: 'Lunch', icon: Sun, order: '9:00 AM', hold: '8:00 AM', where: 'to the office' },
  { name: 'Dinner', icon: Moon, order: '5:00 PM', hold: '4:00 PM', where: 'to your home' },
];

export function Home() {
  return (
    <>
      <section className="hero">
        <picture>
          <source media="(max-width:760px)" srcSet="/site/hero-phone-760.webp" width={760} height={713} />
          <img className="bg" src="/site/hero-2000.webp" srcSet="/site/hero-1200.webp 1200w, /site/hero-2000.webp 2000w" sizes="100vw" width={2000} height={1126} alt="A steel thali with rice and roti, ringed by small bowls of dal, curry, sabzi and curd" {...{ fetchpriority: 'high' }} />
        </picture>
        <div className="wrap">
          <div className="herotext">
            <h1>Home-cooked tiffin from a {CITY} kitchen you choose</h1>
            <p className="lead">See which kitchens deliver to your address, pick a thali, and get lunch, dinner or both brought to your door.</p>
            <Stores />
          </div>
          <Phone screen="home" alt="TIFBOX app home screen, with a card to start a tiffin plan and top-rated kitchens nearby" eager />
        </div>
      </section>

      <div className="sheet">
        <ul className="wrap facts">
          <li><strong>1 meal</strong>is enough to start</li>
          <li><strong>{rupees(PLANS[0].price)}</strong>guide price for a trial</li>
          <li><strong>Free</strong>delivery on every plan</li>
          <li><strong>Cash or UPI</strong>no card needed</li>
        </ul>

        <section className="wrap block">
          <div className="head"><h2>Three thalis, cooked near you</h2><Link to="/meals">More about the meals</Link></div>
          <ul className="thalis">
            {MEALS.map((m) => <li key={m.name}><Photo name={m.photo} alt={alt(m.name)} /><div><h3>{m.name}</h3><p>{m.short}</p></div></li>)}
          </ul>
          <p className="fine">Photos are examples. Each kitchen’s own dishes are in the app.</p>
        </section>

        <section className="wrap block">
          <div className="head"><h2>Order once. Eat all month.</h2><Link to="/how-it-works">See every step</Link></div>
          <Steps />
          <SampleNote />
        </section>

        <section className="daynight">
          <div className="wrap">
            <div>
              <h2>Lunch at the office. Dinner at home.</h2>
              <p className="lead">Order both meals in one plan and give each its own address. If your lunch kitchen doesn’t reach your home, choose another kitchen for dinner.</p>
              <dl className="slots">
                {SLOTS.map(({ name, icon: I, order, hold, where }) => (
                  <div key={name}><dt><I aria-hidden /><span>{name} <small>{where}</small></span></dt><dd>Order for today by <b>{order}</b></dd><dd>Hold today’s by <b>{hold}</b></dd></div>
                ))}
              </dl>
              <p className="fine">Usual times. Some kitchens differ, and the app shows theirs.</p>
            </div>
            <Phone screen="two-places" alt="TIFBOX app: one order with lunch going to the office and dinner going home, from two kitchens" />
          </div>
        </section>

        <section className="wrap block">
          <div className="head"><h2>What does tiffin cost?</h2><Link to="/plans">Compare all five plans</Link></div>
          <PlanPicker />
          <p className="fine">Guide prices for a Student Thali. Prices differ by kitchen and thali, and the app shows your exact total before you order.</p>
        </section>

        <section className="kitchenband">
          <Photo name="kitchen" alt="A pan of curry with fresh coriander, cooking on a stove" sizes="(max-width:760px) 100vw, 60vw" />
          <div className="wrap"><div>
            <h2>You know who’s cooking</h2>
            <p>TIFBOX isn’t one big kitchen. It’s home cooks and small local kitchens, each with a page in the app showing its thalis, delivery hours, distance and ratings.</p>
            <p>Don’t like one? Take a trial meal from the next.</p>
            <Link className="btn ghost" to="/kitchens">How kitchens work</Link>
          </div></div>
        </section>

        <section className="wrap block worries">
          <h2>The usual tiffin worries, sorted</h2>
          <dl>
            <div><dt>What if I don’t like the food?</dt><dd>Order one trial meal first. No plan, no deposit.</dd></div>
            <div><dt>What if I’m going home for a few days?</dt><dd>Hold those days in the app and nothing is delivered. Use up your meals before the plan’s end date.</dd></div>
            <div><dt>Where is my lunch?</dt><dd>The app shows each step: accepted, cooking, ready, picked up, delivered.</dd></div>
            <div><dt>What will I really pay?</dt><dd>The total you see before ordering. Delivery is free, and you pay in cash at the door or by UPI to the kitchen.</dd></div>
          </dl>
        </section>

        <section className="wrap block manage">
          <div><h2>Your plan, in your pocket</h2><p className="lead">Check meals left, follow today’s delivery and hold days you don’t need, all without a phone call.</p><Link to="/why-tifbox">What else the app does</Link></div>
          <div className="trio" tabIndex={0} role="group" aria-label="App screens for managing a plan"><Phone screen="my-plans" alt="TIFBOX app: two plans, one with 9 meals left and one on hold" />
          <Phone screen="tracking" alt="TIFBOX app: lunch picked up by the delivery partner, with a map and progress steps" />
          <Phone screen="hold" alt="TIFBOX app: choosing the dates and slots to hold" /></div>
        </section>

        <section className="wrap block asks">
          <div><h2>Before you order</h2><Link to="/faq">All questions</Link></div>
          <Faqs items={pick('How much does tiffin cost in Jaipur?', 'Where does TIFBOX deliver?', 'Can I hold meals when I am away?', 'How do I pay?', 'Can I cancel and get a refund?')} />
        </section>

        <section className="final">
          <div className="wrap">
            <div><h2>Start with one meal</h2><p className="lead">Try a kitchen near you. If you like it, take the week.</p><Stores /></div>
            <Qr />
          </div>
        </section>
      </div>
    </>
  );
}

const Shot = ({ screen, title, a, children }: { screen: string; title: string; a: string; children: ReactNode }) => (
  <li><Phone screen={screen} alt={`TIFBOX app: ${a}`} /><h3>{title}</h3><p>{children}</p></li>
);

export function HowItWorks() {
  return (
    <>
      <Intro title="How to order tiffin on TIFBOX">Set up a plan once in the app. After that, your meals arrive on the days you chose, and you only open the app when something changes.</Intro>
      <section className="wrap stage">
        <div className="side"><h2>Choose your food</h2><p>Your address comes first, because it decides which kitchens can reach you.</p></div>
        <ol className="shots">
          <Shot screen="code" title="1. Sign in by SMS" a="entering the 6-digit code">Type your mobile number, then the 6-digit code we text you. The code works for 10 minutes.</Shot>
          <Shot screen="location" title="2. Set your address" a="setting a delivery address">Detect your location or search for your area, then place the pin on your door.</Shot>
          <Shot screen="kitchen" title="3. Pick a kitchen" a="a kitchen page with rating, delivery and price">Compare distance, ratings and prices. Open a kitchen to see its thalis and hours.</Shot>
          <Shot screen="thali" title="4. Choose a thali" a="choosing a thali">Student, Office or Healthy. Each card says what the kitchen puts in it.</Shot>
          <Shot screen="plan" title="5. Choose a plan" a="weekly and monthly plans">One trial meal, a week or a month, with one or two meals a day.</Shot>
          <Shot screen="two-addresses" title="6. Set days and slots" a="start date, slots and two addresses">Pick a start date and lunch or dinner. With both, each can go to its own address.</Shot>
        </ol>
      </section>
      <section className="payband">
        <div className="wrap">
          <h2>Pay the way you like</h2>
          <div className="ways2">
            <div><h3>Cash on delivery</h3><p>Pay the delivery partner when your first meal arrives. They record it, and your order shows as paid.</p></div>
            <div>
              <h3>UPI, straight to the kitchen</h3>
              <ol><li>Copy the kitchen’s UPI ID, or open your UPI app from ours.</li><li>Pay the exact amount.</li><li>Send the 12-digit reference number and a screenshot.</li><li>The kitchen checks the payment and starts your plan.</li></ol>
              <p className="fine">Offered when your kitchen takes UPI. Orders split between two kitchens are cash only.</p>
            </div>
            <Phone screen="upi" alt="TIFBOX app: paying a kitchen by UPI" />
          </div>
        </div>
      </section>
      <section className="wrap stage">
        <div className="side"><h2>After you order</h2><p>The kitchen accepts your order, and your days are set. These are the screens you’ll come back to.</p></div>
        <ul className="shots" tabIndex={0} aria-label="Screens you use after ordering">
          <Shot screen="tracking" title="Follow today’s meal" a="following a delivery">See when it’s cooking, ready, picked up and delivered. Lunch and dinner have their own progress.</Shot>
          <Shot screen="plan-details" title="Check your plan" a="plan details with meals remaining">Meals left, the days ahead and the date your plan ends.</Shot>
          <Shot screen="hold" title="Hold days off" a="holding meals">Choose dates, then lunch, dinner or both. Start again when you’re back.</Shot>
        </ul>
      </section>
      <div className="wrap"><SampleNote /></div>
      <Next to="/plans" text="Next" label="Plans and prices" />
    </>
  );
}

export function Meals() {
  return (
    <>
      <Cover title="Daily thalis, cooked in local kitchens" photo="curries">Choose one of three thalis for your plan. The dishes are the kitchen’s own.</Cover>
      <div className="sheet">
        <section className="wrap block">
          <h2 className="sr">The three thalis</h2>
          {MEALS.map((m) => <article className="mealrow" key={m.name}><Photo name={m.photo} alt={alt(m.name)} /><div><h3>{m.name}</h3><p>{m.long}</p><p className="suits"><b>Good for</b> {m.suits}</p></div></article>)}
          <p className="fine">Photos are examples. Each kitchen’s own dishes are in the app.</p>
        </section>
        <section className="wrap asks block">
          <div><h2>Before you pick</h2><p>A few things worth checking on the kitchen’s page.</p></div>
          <dl className="qa">
            <div><dt>Veg or non-veg?</dt><dd>Pure veg kitchens are marked, and one tap filters the list to show only those.</dd></div>
            <div><dt>What’s on the plate today?</dt><dd>Kitchens describe each thali and change dishes over time. Read the kitchen’s page, or call it from there.</dd></div>
            <div><dt>Lunch, dinner or both?</dt><dd>Each kitchen shows the slots it serves. TIFBOX delivers lunch and dinner, not breakfast.</dd></div>
            <div><dt>Any allergies?</dt><dd>Home and small kitchens may handle nuts, dairy, gluten and other allergens. Please <Link to="/contact">ask us</Link> before you order.</dd></div>
          </dl>
        </section>
        <Next to="/kitchens" text="Next" label="Who cooks it" />
      </div>
    </>
  );
}

export function PlansPage() {
  return (
    <>
      <Intro title="Tiffin plans and prices">Start with one meal. Move to a week or a month when you’ve found a kitchen you like.</Intro>
      <section className="wrap"><h2 className="sr">Find your plan</h2><PlanPicker /></section>
      <section className="wrap block">
        <h2>All five plans</h2>
        <div className="tablewrap" tabIndex={0} role="region" aria-label="All plans and prices">
          <table className="plantable">
            <thead><tr><th scope="col">Plan</th><th scope="col">Meals</th><th scope="col">You get</th><th scope="col">From</th><th scope="col">Per meal</th></tr></thead>
            <tbody>{PLANS.map((p) => <tr key={p.name}><th scope="row">{p.name}</th><td>{p.meals}</td><td>{p.rhythm}</td><td><b>{rupees(p.price)}</b></td><td>{p.meals === 1 ? rupees(p.price) : `about ${rupees(Math.round(p.price / p.meals))}`}</td></tr>)}</tbody>
          </table>
        </div>
        <p className="fine">Guide prices for a Student Thali in {CITY}. Prices differ by kitchen and thali. The app shows your exact total before you order.</p>
      </section>
      <section className="wrap asks block">
        <div><h2>How plans work</h2><p>The parts people ask about most.</p></div>
        <dl className="qa">
          <div><dt>One Time or Two Time?</dt><dd>One Time is one meal a day, lunch or dinner. Two Time is both, and costs less per meal. The two meals can go to different addresses.</dd></div>
          <div><dt>What’s included?</dt><dd>The thali you chose from your kitchen, and free delivery.</dd></div>
          <div><dt>How long is a plan valid?</dt><dd>Each plan shows its validity before you order, normally up to 40 days. Unused meals end with the plan.</dd></div>
          <div><dt>Can I skip days?</dt><dd>Yes. Hold any days on a weekly or monthly plan. Your end date stays the same, so fit your meals in before it. If the kitchen itself closes, your plan gets longer instead.</dd></div>
          <div><dt>Can I cancel?</dt><dd>Within 24 hours of your first payment you can get a full refund. After that, read the <Link to="/refund-policy">refund policy</Link>.</dd></div>
        </dl>
      </section>
      <Next to="/how-it-works" text="Next" label="How to order" />
    </>
  );
}

export function Kitchens() {
  return (
    <>
      <Cover title="Real kitchens, close to your address" photo="kitchen">Home cooks and small local kitchens in {CITY} cook for TIFBOX. You choose which one feeds you.</Cover>
      <div className="sheet">
        <section className="wrap block duo">
          <Phone screen="kitchen" alt="TIFBOX app: a kitchen page with its rating, starting price, address and thalis" />
          <div>
            <h2>What a kitchen’s page tells you</h2>
            <ul className="ruled">
              <li><b>How far it is</b> and whether it delivers to your address</li>
              <li><b>Its thalis</b> with what’s in each one and the price</li>
              <li><b>Veg or non-veg</b> marked at the top</li>
              <li><b>Lunch and dinner hours</b></li>
              <li><b>Ratings</b> from customers. A new kitchen says it has none yet</li>
              <li><b>Phone and directions</b> so you can reach it yourself</li>
            </ul>
          </div>
        </section>
        <section className="sandband">
          <div className="wrap duo flip">
            <div>
              <h2>Why you see the kitchens you see</h2>
              <p>Every kitchen has its own delivery area, up to 10 km. The app checks that against your address, so each kitchen you can order from can reach you.</p>
              <p>Sort by distance, rating or price. Filter by veg, lunch or dinner, cuisine and offers.</p>
              <p>If a kitchen closes for a few days in the middle of your plan, those meals move to the end and your plan gets longer.</p>
            </div>
            <Phone screen="filter" alt="TIFBOX app: sort and filter options for kitchens" />
          </div>
        </section>
        <section className="wrap block duo" id="cook">
          <Phone screen="cooking" alt="TIFBOX kitchen app: how many of each thali to cook for lunch today" />
          <div>
            <h2>Do you run a kitchen in {CITY}?</h2>
            <p className="lead">Cook what you’re good at. TIFBOX brings the orders into one app.</p>
            <ul className="ruled">
              <li><b>Accept or turn down</b> each new order</li>
              <li><b>See what to cook</b>, added up by thali for each day and slot</li>
              <li><b>Set your delivery hours</b> and close for days off</li>
              <li><b>Get UPI payments</b> straight to your own UPI ID</li>
            </ul>
            <Link className="btn" to="/contact?topic=kitchen">Ask about cooking with us</Link>
          </div>
        </section>
        <div className="wrap"><SampleNote /></div>
        <Next to="/delivery-info" text="Next" label="Delivery areas and times" />
      </div>
    </>
  );
}

export function Why() {
  const people: [string, string][] = [
    ['Students in a PG or hostel', 'Skip the mess on days you want something better, or take a monthly Two Time plan and stop thinking about food. Going home for a festival? Hold those days.'],
    ['People at work', 'Lunch comes to your desk, dinner to your door, on one plan. You’ll know when each one is on its way.'],
    ['Families and older parents', 'Order for another address and pay by UPI, or let them pay in cash. Add a landmark so the partner finds the door.'],
    ['Offices and groups', 'Need meals for a team? Tell us how many and where, and we’ll answer by phone or email.'],
  ];
  const can: [string, string][] = [
    ['Search and filter', 'By kitchen, dish, cuisine, veg, rating and slot'], ['Save addresses', 'Home, office, or a parent’s house'], ['Carry on later', 'Your choices are kept if you stop halfway'],
    ['Offers and wallet credit', 'Add a code or use credit at the last step'], ['Order alerts', 'Confirmed, picked up, delivered, in one list'], ['Rate a meal', 'Your rating helps the next person choose'],
    ['Order again', 'Repeat a past order from the home screen'], ['Get help', 'Call, WhatsApp or write to the team'],
  ];
  return (
    <>
      <Cover title="Good food every day, without the daily decision" photo="paneer">Cooking after work, ordering in again, or a mess with one menu. TIFBOX is the fourth option.</Cover>
      <div className="sheet">
        <section className="wrap block">
          <h2>Made for weeks like yours</h2>
          <dl className="people">{people.map(([t, x]) => <div key={t}><dt>{t}</dt><dd>{x}{t.startsWith('Offices') && <> <Link to="/contact?topic=bulk">Ask for a quote</Link></>}</dd></div>)}</dl>
        </section>
        <section className="sandband">
          <div className="wrap duo flip">
            <div>
              <h2>Everything stays in the app</h2>
              <dl className="can">{can.map(([t, x]) => <div key={t}><dt>{t}</dt><dd>{x}</dd></div>)}</dl>
            </div>
            <Phone screen="alerts" alt="TIFBOX app: alerts about a picked-up lunch and a plan that resumes soon" />
          </div>
        </section>
        <div className="wrap"><SampleNote /></div>
        <Next to="/plans" text="Next" label="Plans and prices" />
      </div>
    </>
  );
}

export function Delivery() {
  return (
    <>
      <Intro title={`Tiffin delivery in ${CITY}`}>TIFBOX delivers lunch and dinner inside {CITY}. Your address decides which kitchens you can order from.</Intro>
      <section className="wrap clock">
        <h2 className="sr">Lunch and dinner cut-off times</h2>
        {SLOTS.map(({ name, icon: I, order, hold }) => (
          <div key={name}><h3><I aria-hidden />{name}</h3><dl><div><dt>Order for today by</dt><dd>{order}</dd></div><div><dt>Hold today’s meal by</dt><dd>{hold}</dd></div></dl></div>
        ))}
        <p className="fine">These are the usual times. Some kitchens close earlier or later, and the app always shows the dates and slots still open.</p>
      </section>
      <section className="wrap block duo">
        <Phone screen="map" alt="TIFBOX app: placing the pin on the exact delivery spot" />
        <div>
          <h2>Does TIFBOX reach my street?</h2>
          <p>Enter your address in the app and it lists the kitchens that deliver there. Each kitchen covers its own area, up to 10 km, so the list changes from one part of {CITY} to another.</p>
          <p>Move the map until the pin sits on your door, then add your flat number and a landmark.</p>
          <p className="pill"><MapPin aria-hidden />Only in {CITY} for now</p>
        </div>
      </section>
      <section className="sandband">
        <div className="wrap duo flip">
          <div>
            <h2>From the kitchen to your door</h2>
            <ol className="ruled count"><li>The kitchen accepts your order</li><li>Your meal is cooked and packed</li><li>A delivery partner picks it up. You can call them from the app</li><li>It’s delivered, and the app says so</li></ol>
            <p>Kitchens set their own hours, and your order shows the window for each meal. Traffic and weather can still cause delays.</p>
            <p>Got a tiffin box from last time? Keep it ready. The partner collects it at your next delivery.</p>
          </div>
          <Phone screen="tracking" alt="TIFBOX app: a lunch on its way, with progress steps" />
        </div>
      </section>
      <section className="wrap asks block">
        <div><h2>Good to know</h2></div>
        <dl className="qa">
          <div><dt>What does delivery cost?</dt><dd>Nothing. It’s free on the plans in the app.</dd></div>
          <div><dt>Do I pay at the door?</dt><dd>If you chose cash, yes, with your first meal. If the kitchen has confirmed your UPI payment, there’s nothing to pay.</dd></div>
          <div><dt>What if a meal is late, missing or wrong?</dt><dd>Tell us the same day, in the app or on our <Link to="/contact?topic=delivery">contact page</Link>. Please have your order number ready.</dd></div>
        </dl>
      </section>
      <div className="wrap"><SampleNote /></div>
      <Next to="/faq" text="Still unsure?" label="Read the answers" />
    </>
  );
}

export function FaqPage() {
  const groups = [...new Set(FAQS.map((f) => f.group))];
  return (
    <>
      <Intro title="Help and answers">Can’t find your question? <Link to="/contact">Ask the TIFBOX team</Link>.</Intro>
      <div className="wrap block tight">{groups.map((g) => <section key={g} className="asks faqgroup"><div><h2>{g}</h2></div><Faqs items={FAQS.filter((f) => f.group === g)} /></section>)}</div>
      <Next to="/contact" text="Need a person?" label="Contact us" />
    </>
  );
}

export function About() {
  return (
    <>
      <Cover title={`We connect ${CITY} with its home kitchens`} photo="pulao">Some people need a proper meal every day. Others are very good at cooking one. TIFBOX sits in between.</Cover>
      <div className="sheet">
        <section className="wrap block about">
          <Photo name="leaf" alt="Rice, sabzi, papad and chutney served on a banana leaf" />
          <div className="prose">
            <h2>What we do</h2>
            <p>Kitchens list their thalis, hours and delivery area. You choose a kitchen, a thali and a plan in the app. The kitchen cooks, a delivery partner brings the meal, and our team steps in when something needs sorting out.</p>
            <h2>What we care about</h2>
            <p>You should know who is cooking, what it costs and when it arrives, before you pay. You should be able to try one meal before a month of them. And a change of plans shouldn’t need three phone calls.</p>
            <h2>Where we are</h2>
            <p>TIFBOX works in {CITY}, and only in {CITY} for now. You can reach us on <a href={PHONE_LINK}>{PHONE}</a>.</p>
            <h2>Cook with us</h2>
            <p>Do you run a home kitchen or a small tiffin business? <Link to="/kitchens">See what TIFBOX does for kitchens</Link>.</p>
          </div>
        </section>
        <Next to="/contact" text="Say hello" label="Contact us" />
      </div>
    </>
  );
}

export function Contact() {
  return (
    <>
      <Intro title="Contact TIFBOX">Asking about an order? Have your order number ready. It’s in the app under Orders.</Intro>
      <section className="wrap contact">
        <div>
          <h2>Talk to us</h2>
          <ul className="ways">
            <li><a href={WHATSAPP}><MessageCircle aria-hidden /><span><strong>WhatsApp</strong>{PHONE}</span></a></li>
            <li><a href={PHONE_LINK}><PhoneIcon aria-hidden /><span><strong>Call</strong>{PHONE}</span></a></li>
            <li><a href={`mailto:${EMAIL}`}><Mail aria-hidden /><span><strong>Email</strong>{EMAIL}</span></a></li>
          </ul>
        </div>
        <div><h2>Write to us</h2><ContactForm /></div>
      </section>
    </>
  );
}

type Device = 'android' | 'ios' | 'other';
const device = (): Device => (/android/i.test(navigator.userAgent) ? 'android' : /iphone|ipad|ipod/i.test(navigator.userAgent) || (/mac/i.test(navigator.platform) && navigator.maxTouchPoints > 1) ? 'ios' : 'other');

const GALLERY = [
  ['kitchens', 'Kitchens that reach you', 'nearby kitchens'], ['kitchen', 'Thalis, prices and ratings', 'a kitchen page'], ['plan', 'Weekly and monthly plans', 'plan prices'], ['two-addresses', 'Lunch and dinner, two addresses', 'two delivery addresses'],
  ['upi', 'UPI to the kitchen', 'paying by UPI'], ['tracking', 'Every step of today’s meal', 'following a delivery'], ['plan-details', 'Meals left and days ahead', 'plan details'], ['hold', 'Days off, held', 'holding meals'],
] as const;

/** Phones go straight to their store. `?stay` keeps the page open. */
export function Download() {
  const { search } = useLocation();
  useEffect(() => {
    if (new URLSearchParams(search).has('stay')) return;
    const d = device();
    const store = d === 'android' ? PLAY_STORE : d === 'ios' ? APP_STORE : '';
    if (store) window.location.replace(store);
  }, [search]);
  return (
    <>
      <section className="getit">
        <div className="wrap">
          <div>
            <h1>Get the TIFBOX app</h1>
            {PUBLISHED ? <p className="lead">Choose a kitchen, order your plan and manage every meal from your phone.</p>
              : <p className="lead">The app isn’t in the app stores yet. Send us a WhatsApp message and we’ll tell you when it is, or call <a href={PHONE_LINK}>{PHONE}</a> if you’d like tiffin before then.</p>}
            <Stores />
            <Qr />
          </div>
          <div className="pair"><Phone screen="sign-in" alt="TIFBOX app opening screen: sign in or join with a mobile number" eager /><Phone screen="home" alt="TIFBOX app home screen" eager /></div>
        </div>
      </section>
      <section className="gallery">
        <div className="wrap"><h2>A look inside</h2></div>
        <ul tabIndex={0} aria-label="App screens">{GALLERY.map(([s, t, a]) => <li key={s}><Phone screen={s} alt={`TIFBOX app: ${a}`} /><p>{t}</p></li>)}</ul>
        <div className="wrap"><SampleNote /></div>
      </section>
      <section className="wrap asks block last">
        <div><h2>What you’ll need</h2></div>
        <dl className="qa">
          <div><dt>A mobile number</dt><dd>We text you a code to sign in. No password and no email.</dd></div>
          <div><dt>An address in {CITY}</dt><dd>It decides which kitchens you see, so set it first.</dd></div>
          <div><dt>Cash or a UPI app</dt><dd>You pay for food, not for the app. TIFBOX never asks for a card number.</dd></div>
        </dl>
      </section>
    </>
  );
}

const PLACES: Record<string, string> = { orders: 'your orders', plans: 'your plans', alerts: 'your alerts', profile: 'your profile', help: 'help' };

/** Where `tifbox.in/open/...` lands when the phone did not open the app itself. */
export function OpenApp() {
  const name = useLocation().pathname.split('/')[2] ?? '';
  const place = PLACES[name] ? name : '';
  const [href, setHref] = useState('');
  useEffect(() => {
    const d = device();
    if (d === 'android') setHref(`intent://${place || 'home'}#Intent;scheme=tifbox;package=${ANDROID_PACKAGE};S.browser_fallback_url=${encodeURIComponent(`${SITE}/download`)};end`);
    if (d === 'ios') setHref(`tifbox://${place || 'home'}`);
  }, [place]);
  return (
    <section className="wrap block narrow center">
      <h1>Open {PLACES[place] ?? 'TIFBOX'} in the app</h1>
      <p className="lead">{href ? 'You need the TIFBOX app on this phone.' : 'This link opens in the TIFBOX app on your phone.'}</p>
      <div className="row">{href && <a className="btn" href={href}>Open the app</a>}<Link className={href ? 'btn ghost' : 'btn'} to="/download">Get the app</Link></div>
    </section>
  );
}

export function DeleteAccount() {
  return (
    <>
      <Intro title="Delete your TIFBOX account">In the app, open Profile, then Settings, then Delete my account. You can also send the request from this page.</Intro>
      <section className="wrap contact">
        <div className="prose">
          <h2>What happens next</h2>
          <p>We check that the request comes from the account holder. If a plan is still running or money is due, we contact you to settle it first.</p>
          <h2>What is deleted</h2><p>Your profile, saved addresses and sign-in.</p>
          <h2>What may be kept</h2><p>Records of past orders and payments that we need for accounts, tax or a dispute.</p>
        </div>
        <ContactForm deleting />
      </section>
    </>
  );
}

export function Privacy() {
  return (
    <>
      <Intro title="Privacy Policy">What we collect, why we need it and the choices you have.</Intro>
      <section className="wrap block narrow prose legaltext">
        <h2>What we collect</h2>
        <ul><li>Your name, mobile number and email</li><li>Your delivery addresses and their position on the map</li><li>Your orders, plans, held meals, wallet credit and payments</li><li>For UPI payments, the payment number and the screenshot you send</li><li>Ratings, reviews and messages you send us</li></ul>
        <h2>Location</h2><p>The app asks for your location only when you choose to detect it. We use it to find kitchens that reach you. It is stored only as part of an address you save.</p>
        <h2>Payments</h2><p>You pay in cash on delivery, or by UPI straight to your kitchen in your own UPI app. We do not ask for or store your card or bank details. Only you, your kitchen and TIFBOX can open the screenshot of a UPI payment.</p>
        <h2>Who sees your information</h2><p>The kitchen and delivery partner for your order see your name, delivery address, phone number and order details so they can bring your meal. Companies that host our database, sign-in, text messages and maps handle information on our behalf. We do not use your information for anyone else’s advertising.</p>
        <h2>Reviews</h2><p>If you review a meal, others can see your first name, rating and comment.</p>
        <h2>On this website</h2><p>These pages do not use advertising cookies, and there is nothing to sign in to. If you use the contact form, we store what you write in it so we can answer.</p>
        <h2>Your choices</h2><p>You can see and change your details in your profile. You can ask us to <Link to="/delete-account">delete your account</Link>, or <Link to="/contact">contact us</Link> with any question about your information.</p>
      </section>
    </>
  );
}

export function Terms() {
  return (
    <>
      <Intro title="Terms of Service">Please read these terms before you order a TIFBOX plan.</Intro>
      <section className="wrap block narrow prose legaltext">
        <h2>1. Plans</h2><p>TIFBOX offers trial, weekly and monthly tiffin plans. By ordering, you agree to pay the price shown for your plan. Plans depend on which kitchens deliver to your address.</p>
        <h2>2. Payment</h2><p>Orders are paid in cash on delivery, or by UPI to the kitchen if it takes UPI. An order shows as paid once the delivery partner has recorded the cash or the kitchen has confirmed the UPI payment. A UPI order that is not paid before the last time to order is cancelled.</p>
        <h2>3. Delivery</h2><p>We aim to deliver lunch by 1:30 PM and dinner by 8:30 PM, or in the window your order shows. Times may vary with traffic or weather. If we are significantly late, we provide credit to your wallet.</p>
        <h2>4. Holding meals</h2><p>You can hold a same-day lunch until 8 AM and a same-day dinner until 4 PM. A later request applies from the next delivery. Held meals are not delivered. If a kitchen closes for some days, those meals move to the end of your plan.</p>
        <h2>5. Validity</h2><p>Your plan’s validity is shown before you order and is normally not more than 40 days from the start date. Meals not used by then expire and cannot be refunded or carried forward.</p>
        <h2>6. Cancellation and refunds</h2><p>These are covered by the <Link to="/refund-policy">Cancellation and Refund Policy</Link>.</p>
        <h2>7. Your account</h2><p>Keep your details correct and never share the code we send you to sign in. We may refuse orders or block an account that is misused.</p>
        <h2>8. Contact</h2><p>Questions about these terms? <Link to="/contact">Contact us</Link>.</p>
      </section>
    </>
  );
}

export function Refunds() {
  return (
    <>
      <Intro title="Cancellation and Refund Policy">How to cancel, and what you get back.</Intro>
      <section className="wrap block narrow prose legaltext">
        <h2>Within 24 hours</h2><p>If you cancel within 24 hours of your first payment, you can get a full refund.</p>
        <h2>After 24 hours</h2><p>We may offer credit to your TIFBOX wallet for the unused part of the plan, at our discretion. Meals already delivered and expired meals are not refunded.</p>
        <h2>If a kitchen turns down your order</h2><p>The order is cancelled. Nothing is due, any wallet credit you used goes back to your wallet, and a UPI payment you made is returned.</p>
        <h2>How to cancel</h2><p>Send us your order number by <a href={WHATSAPP}>WhatsApp</a>, by phone on <a href={PHONE_LINK}>{PHONE}</a>, or through the <Link to="/contact">contact form</Link>. To skip a few days only, hold those meals in the app instead.</p>
        <h2>How refunds are paid</h2><p>A refund can be added to your wallet or returned in cash, by UPI or by bank transfer. The app shows an alert when it is recorded.</p>
      </section>
    </>
  );
}

export function NotFound() {
  return <section className="wrap block narrow center"><h1>We can’t find that page</h1><p className="lead">The address may be old or mistyped.</p><div className="row"><Link className="btn" to="/">Go to the home page</Link><Link className="btn ghost" to="/contact">Contact us</Link></div></section>;
}
