#!/usr/bin/env python3
"""Stress-test data for the Many Hands mobile app (Firebase project community-dd944).

Adds members, issues, tasks and comments ON TOP OF whatever is already in the database.
It never edits or deletes existing documents:
  * new members get new Auth accounts; existing members are only signed in, never rewritten
  * every seeded issue/task/comment has a fixed id (seed-...) and is written with
    "must not exist yet", so running the script again skips what is already there

Everything goes through the public REST API as the member doing the action, so the
normal firestore.rules apply exactly as they do in the app. No admin key is needed.

Targets: 20+ members, 60 issues, 200+ tasks, and every member assigned at least
10 tasks spread across at least 5 different issues.

Usage:  python3 mobile/tool/seed_data.py            (add the data)
        python3 mobile/tool/seed_data.py --check    (only print counts and per-member coverage)
"""
import json
import random
import sys
import urllib.error
import urllib.request
from collections import defaultdict
from datetime import date, timedelta

API_KEY = "AIzaSyAPz91sihhQVXQ0eMqdqUXehkTrHs16CNg"
PROJECT = "community-dd944"
PASSWORD = "community123"  # same password the earlier seed script used for demo accounts
DOCS = f"projects/{PROJECT}/databases/(default)/documents"
BASE = f"https://firestore.googleapis.com/v1/{DOCS}"
AUTH = "https://identitytoolkit.googleapis.com/v1/accounts"

random.seed(403)  # same data every run
TODAY = date.today()

# Demo accounts from the first seed script (tool/seed_members.py in the community repo).
OLD_DEMO_EMAILS = [f"{n}@example.com" for n in
                   "alice brian carmen david emma farid grace hector isabel jamal keiko liam".split()]

NEW_MEMBERS = [
    ("Maria Santos", "(555) 010-0113"),
    ("Nathan Brooks", "(555) 010-0114"),
    ("Olivia Patel", "(555) 010-0115"),
    ("Priya Raman", "(555) 010-0116"),
    ("Quinn Murphy", "(555) 010-0117"),
    ("Rosa Alvarez", "(555) 010-0118"),
    ("Samuel Okafor", "(555) 010-0119"),
    ("Tara Nguyen", "(555) 010-0120"),
    ("Victor Hale", "(555) 010-0121"),
    ("Wendy Park", "(555) 010-0122"),
]

# (title, description, status, [ "task title :: task description", ... ])
ISSUES = [
    ("Thanksgiving turkey drive is short on birds", "We pledged 300 turkeys for families and only have 180 so far. Need donations and a backup purchase plan before the 24th.", "in_progress", [
        "Call Fresh Market about a bulk turkey discount :: They gave us 15% off last year. Ask for Dana in the meat department.",
        "Post turkey drive reminder on Facebook and Nextdoor :: Include drop-off hours and the freezer address.",
        "Pick up turkeys from St. Mark's collection :: About 40 birds. Bring the van and the coolers.",
        "Update the turkey count sheet daily :: Shared sheet in the Drive folder, column C.",
        "Make a waitlist for families who miss out :: Offer a grocery gift card instead.",
    ]),
    ("Walk-in freezer temperature alarm keeps tripping", "The alarm went off three nights this week. Readings hit 15°F. Product may be at risk.", "open", [
        "Schedule a refrigeration tech visit :: Coldline Services has our service contract.",
        "Log freezer temps twice a day until fixed :: Clipboard on the freezer door.",
        "Move ice cream and meat to the backup chest freezer :: Label everything with the date moved.",
        "Check the door gasket for gaps :: Dollar bill test all the way around.",
        "Ask the board about a freezer replacement fund :: Get a ballpark quote first.",
    ]),
    ("Saturday distribution line wraps around the block", "Clients are waiting 90+ minutes in the cold. Need a faster flow and somewhere warm to wait.", "open", [
        "Pilot numbered tickets for Saturday pickup :: Hand out at the door; call numbers in groups of ten.",
        "Borrow folding chairs from the church hall :: 30 chairs for the waiting area.",
        "Set up a coffee and hot cocoa table :: Use the donated urns in storage.",
        "Add a second checkout table :: Needs one more volunteer with a tablet.",
        "Time ten clients start to finish :: So we can compare before and after.",
    ]),
    ("Need drivers for homebound senior deliveries", "Eighteen seniors on the delivery list and only four regular drivers. Routes are running late.", "in_progress", [
        "Recruit three new delivery drivers :: Ask at the Rotary meeting and on the volunteer email list.",
        "Re-plan delivery routes by neighborhood :: North, Central and Riverside loops.",
        "Print driver route sheets with phone numbers :: One sheet per route, updated weekly.",
        "Call seniors to confirm Tuesday delivery window :: 10am to 1pm.",
        "Buy insulated delivery bags :: Six bags, about $20 each.",
    ]),
    ("Volunteer sign-in is still on paper", "Paper sheets get lost and we can't report volunteer hours to our grant funders.", "open", [
        "Set up a sign-in tablet at the front desk :: Kiosk mode so it only shows the sign-in form.",
        "Type up last quarter's paper sign-in sheets :: Boxes are in the office filing cabinet.",
        "Write a one-page sign-in how-to :: Tape it next to the tablet.",
        "Export monthly volunteer hours report :: Due to United Way on the 5th.",
    ]),
    ("Winter coat drive", "Families are asking for coats, gloves and hats, especially kids' sizes.", "in_progress", [
        "Put coat donation bins at the library and rec center :: Get permission from both managers first.",
        "Sort donated coats by size :: Kids, teen, adult. Toss anything torn.",
        "Take damaged-but-warm coats to the laundromat :: Suds Up gives us a discount.",
        "Set up a coat rack at Saturday distribution :: Clients pick one coat per person.",
        "Ask the high school to collect gloves and hats :: Student council offered to help.",
    ]),
    ("Community garden beds need winter prep", "The twelve raised beds behind the building need clearing and covering before the first hard freeze.", "open", [
        "Pull dead tomato and squash plants :: Diseased plants go in the trash, not compost.",
        "Spread compost over the empty beds :: About two wheelbarrows per bed.",
        "Plant garlic in beds 3 and 4 :: Seed garlic is in the shed.",
        "Cover beds with straw mulch :: Ten bales donated by Hillside Farm.",
        "Drain and store the garden hoses :: Hang them in the shed.",
    ]),
    ("Pallet jack is broken", "The hydraulic pallet jack won't lift. Friday's truck delivery has to be unloaded by hand.", "open", [
        "Get a quote to repair the pallet jack :: Try Midstate Equipment first.",
        "Borrow a pallet jack from the hardware store for Friday :: Ask for the manager, Ray.",
        "Line up four extra volunteers for Friday unloading :: Truck arrives around 9am.",
        "Check the warranty paperwork :: Bought in 2023, receipt should be in the office.",
    ]),
    ("Spanish-language signage is missing", "About a third of our clients speak Spanish but every sign is English-only.", "open", [
        "List every sign that needs translating :: Door, intake, shelves, bathroom, exits.",
        "Translate the signs into Spanish :: Have a second native speaker check them.",
        "Print and laminate the bilingual signs :: The library has a laminator we can use.",
        "Add Spanish to the hours sign on the front door :: Include the holiday hours too.",
    ]),
    ("Expired items found on pantry shelves", "Several cans and cereal boxes past their best-by date were found during Tuesday's shift.", "resolved", [
        "Check every shelf for expired items :: Use the date guide on the wall for what we can still give out.",
        "Start first-in-first-out shelving :: New stock goes behind older stock.",
        "Make a monthly date-check schedule :: Rotate the job between shift leads.",
        "Donate safe but past-date items to the animal shelter :: They take dry goods only.",
    ]),
    ("School backpack weekend meal program", "Lincoln Elementary asked us to send food home with 45 kids every Friday.", "in_progress", [
        "Get the final student count from the school counselor :: She said 45, but it may grow.",
        "Make a kid-friendly weekend menu :: Shelf-stable, no can opener needed.",
        "Pack backpacks Thursday evenings :: Assembly line in the back room, about 1 hour.",
        "Deliver backpacks to the school office by 8am Friday :: Ask for Ms. Greene.",
        "Apply for the Kids Hunger grant :: Deadline is the end of the month.",
    ]),
    ("County grant report is due", "Quarterly report for the County Emergency Food grant is due on the 15th. We need numbers from every program.", "open", [
        "Pull households-served numbers for the quarter :: From the intake system.",
        "Collect pounds-distributed numbers :: The warehouse scale log has these.",
        "Write the program narrative section :: Two pages, include one client story.",
        "Get the treasurer to sign the expense summary :: Needs a wet signature.",
        "Submit the report on the county portal :: Login is in the shared password manager.",
    ]),
    ("Leaky roof over dry storage", "Water is dripping onto the cereal shelves when it rains. A few boxes were ruined.", "in_progress", [
        "Move cereal and paper goods away from the leak :: Use the empty shelves by the back door.",
        "Put buckets and a tarp under the leak :: Check them after every rain.",
        "Get three roofing quotes :: Landlord said he'll split the cost.",
        "Take photos of the damage for insurance :: Include the ruined boxes.",
    ]),
    ("Holiday toy drive coordination", "We're partnering with the fire department on toys for 120 kids this December.", "open", [
        "Confirm toy drop-off locations with the fire station :: Station 4 and Station 7.",
        "Make the age-group wish lists :: 0-3, 4-7, 8-12, teens.",
        "Recruit gift wrappers for the wrap night :: Need about 15 people.",
        "Buy wrapping paper and tape :: Dollar store, keep receipts.",
        "Schedule family toy pickup times :: 15-minute slots on Dec 20.",
    ]),
    ("Website hours are out of date", "The website still shows summer hours. Clients have shown up when we're closed.", "resolved", [
        "Update the hours on the website :: Winter hours: Tue/Thu 3-7, Sat 9-12.",
        "Update hours on Google Maps :: Need the business account login.",
        "Add the holiday closure dates :: Thanksgiving, Christmas Eve and Day, New Year's Day.",
    ]),
    ("Grocery rescue pickups from Fresh Market", "Fresh Market will give us their day-old bread and produce if we pick up daily.", "in_progress", [
        "Sign the food donation agreement :: Covered by the Good Samaritan Act.",
        "Build a weekday pickup schedule :: Pickup window is 8 to 9pm.",
        "Get the van's cooler fixed for produce runs :: The latch is broken.",
        "Weigh and log every rescue pickup :: For the monthly pounds report.",
        "Sort rescued produce the next morning :: Compost anything that's turned.",
    ]),
    ("Diaper and baby formula shortage", "We've been out of size 4 and 5 diapers for two weeks and formula is running low.", "open", [
        "Reach out to the diaper bank network :: They do monthly allocations.",
        "Start an online wish list for diapers and formula :: Ship directly to the pantry.",
        "Ask local pediatric offices to post a donation flyer :: Three offices nearby.",
        "Set a per-family diaper limit until restocked :: One pack per family per week.",
        "Track formula brands requested most :: So we buy the right ones.",
    ]),
    ("Parking lot potholes", "Two big potholes by the loading dock. A volunteer twisted an ankle last week.", "open", [
        "Mark the potholes with cones :: Cones are in the shed.",
        "Ask the landlord to patch the lot :: Lease says he covers the parking lot.",
        "Write up the volunteer injury incident :: Send to our insurance contact.",
    ]),
    ("Food safety certification renewals", "Four shift leads have ServSafe certificates expiring this winter.", "open", [
        "List whose food safety certificates expire and when :: Check the binder in the office.",
        "Sign up shift leads for the ServSafe class :: County offers it free in January.",
        "Book a room for the online exam :: Needs a quiet room and webcam.",
        "File the new certificates in the binder :: Make copies for the health inspector.",
    ]),
    ("Thank-you notes for fall donors", "Over 80 people gave during the fall appeal. They all deserve a personal thank-you.", "in_progress", [
        "Export the fall donor list :: From the donation platform, Sept to Nov.",
        "Write handwritten notes for donors over $250 :: About 20 notes.",
        "Send email thank-yous for everyone else :: Use the template in the shared Drive.",
        "Mail tax receipt letters :: Must go out before January 31.",
    ]),
    ("Mobile pantry at Riverside Apartments", "Riverside residents can't get to us easily. The manager offered the community room once a month.", "open", [
        "Visit the Riverside community room :: Check outlets, tables and where the truck can park.",
        "Make flyers for Riverside residents :: English and Spanish.",
        "Pack 60 boxes for the first mobile pantry :: Shelf-stable plus produce.",
        "Recruit volunteers for the first Riverside date :: Need 8 people.",
        "Survey residents after the first visit :: What should we bring next time?",
    ]),
    ("Hygiene kit assembly", "Clients keep asking for soap, toothpaste and period products. We have donations but no kits.", "open", [
        "Inventory donated hygiene items :: Count by item type.",
        "Buy zip bags for kits :: Gallon size, 500 count.",
        "Hold a kit-packing night :: Pizza for volunteers.",
        "Add hygiene kits to the Saturday checklist :: One per household.",
    ]),
    ("Van needs oil change and new tires", "The delivery van is 2,000 miles past due for an oil change and the front tires are bald.", "in_progress", [
        "Book the van in at Quick Lube :: They donate the oil change.",
        "Get quotes for two front tires :: Ask for the nonprofit discount.",
        "Find a backup vehicle for deliveries that day :: Maybe borrow the church van.",
        "Start a van maintenance log :: Keep it in the glove box.",
    ]),
    ("Annual 5K fundraiser planning", "The Turkey Trot 5K is our biggest fundraiser. We need a new route since the park is under construction.", "open", [
        "Map a new 5K route :: Avoid the park. Check it with the city.",
        "Apply for the city race permit :: Takes three weeks to approve.",
        "Ask local businesses to sponsor the race :: Sponsor levels are in the packet.",
        "Order race T-shirts :: Final count after early registration.",
        "Recruit course marshals :: One at every turn, about 12 people.",
    ]),
    ("Halal and kosher options requested", "Several families have asked for halal and kosher food. Right now we can't offer any.", "open", [
        "Ask the mosque and synagogue about donation partnerships :: Both are within a mile.",
        "Add halal and kosher labels to the shelves :: A separate small section.",
        "Add a dietary needs question to the intake form :: Optional question.",
        "Research halal and kosher food wholesalers :: Compare prices.",
    ]),
    ("Recruit youth volunteers from the high school", "Students need service hours and we need Saturday help. Let's connect.", "open", [
        "Present at the high school volunteer fair :: Bring the banner and sign-up sheet.",
        "Write a youth volunteer permission form :: Required for anyone under 18.",
        "Make a youth orientation checklist :: Safety, lifting, client privacy.",
        "Sign off on student service-hour forms :: Shift lead signs at the end of each shift.",
    ]),
    ("Warehouse shelving reorganization", "Nobody can find anything in the back warehouse. Items are stored all over the place.", "in_progress", [
        "Sketch a new warehouse layout :: Group by food category.",
        "Label every shelf section :: Big printed labels, both languages.",
        "Move canned goods to the front shelves :: They're the heaviest and used most.",
        "Toss broken shelving units :: Two units in the back corner.",
        "Train shift leads on the new layout :: Five-minute walk-through.",
    ]),
    ("Senior lunch program needs a new cook", "Our volunteer cook is moving away in December. We serve 35 seniors every Wednesday.", "open", [
        "Post the volunteer cook opening :: Volunteer board and church bulletin.",
        "Write down the current lunch recipes :: Before Martha leaves.",
        "Line up substitute cooks for December :: At least two backups.",
        "Check the kitchen equipment before the handoff :: Oven, mixer, steamer.",
    ]),
    ("Client intake wait times are too long", "New clients wait 20+ minutes because intake is long and done by hand.", "open", [
        "Shorten the intake form to one page :: Drop questions we never use.",
        "Add a second intake volunteer on Saturdays :: The busiest day.",
        "Let returning clients check in by scanning a card :: Print simple barcode cards.",
        "Time intake for a week :: Before and after the changes.",
    ]),
    ("Composting program for spoiled produce", "We throw out about 200 lbs of spoiled produce a week. It could be compost.", "open", [
        "Contact the city compost program :: They might pick up for free.",
        "Buy two compost bins for the garden :: Tumbler style.",
        "Train volunteers on what can be composted :: Make a simple sign.",
        "Track pounds composted each week :: Good for grant reports.",
    ]),
    ("Pet food pantry pilot", "Clients are sharing their food with their pets. A local pet store offered to donate.", "open", [
        "Pick up the first pet food donation :: Paws & Claws on Main St.",
        "Set up a small pet food shelf :: Dog and cat, wet and dry.",
        "Ask about pets at intake :: Just 'Do you have pets?'.",
        "Report pilot results to the pet store :: How many families after one month.",
    ]),
    ("Snow removal plan", "Last winter nobody shoveled the ramp and a client slipped. We need a plan before the first snow.", "open", [
        "Buy ice melt and two shovels :: Pet-safe ice melt.",
        "Make a snow-shoveling volunteer rotation :: Whoever opens shovels first.",
        "Ask the landlord about plowing the lot :: Should be in the lease.",
        "Put up a 'watch your step' sign at the ramp :: Laminated.",
    ]),
    ("Social media posts have stalled", "We haven't posted in six weeks. Donations always dip when we go quiet.", "open", [
        "Make a two-post-a-week content calendar :: Volunteer spotlight, needs list, events.",
        "Take photos at Saturday distribution :: No client faces without permission.",
        "Write a volunteer spotlight post :: Start with our longest-serving volunteer.",
        "Post this week's most-needed items :: Diapers, cereal, canned protein.",
    ]),
    ("Bulk rice delivery arriving Friday", "Two tons of rice from the regional food bank arrive Friday morning and need repacking.", "in_progress", [
        "Clear floor space in the warehouse for the rice :: Near the loading dock.",
        "Buy 1,000 two-pound bags :: Food-grade bags with twist ties.",
        "Set up a repacking station with the scale :: Two tables and the digital scale.",
        "Schedule a repacking volunteer shift :: Saturday afternoon, about 10 people.",
    ]),
    ("Volunteer appreciation night", "Our volunteers gave over 6,000 hours this year. Let's throw them a party in January.", "open", [
        "Book the community center hall :: Third Saturday in January.",
        "Order certificates for top volunteers :: Over 100 hours this year.",
        "Ask restaurants to donate food :: Pizza place and the taqueria said maybe.",
        "Make a slideshow of the year's photos :: Five minutes long.",
        "Send invitations to all volunteers :: Email and a printed flyer.",
    ]),
    ("Allergy labels on prepared meals", "A client with a peanut allergy almost took a meal that had peanut sauce.", "resolved", [
        "Make allergen label stickers :: Peanut, tree nut, dairy, gluten, egg, soy, shellfish.",
        "Label every prepared meal before it goes out :: Kitchen lead checks it.",
        "Post the allergen list next to the meal fridge :: Updated each week.",
    ]),
    ("Intake tablet is broken", "The front desk tablet screen cracked and doesn't respond to touch.", "open", [
        "Check if the tablet is still under warranty :: Bought last spring.",
        "Set up the old laptop as a temporary intake station :: Bring it from the office.",
        "Get a rugged case for the replacement tablet :: So this doesn't happen again.",
    ]),
    ("Partnership with the farmers market", "The Saturday farmers market wants to donate leftover produce at closing.", "open", [
        "Meet the farmers market manager :: Talk about pickup time and amounts.",
        "Arrange a weekly pickup at 1pm Saturday :: Right as the market closes.",
        "Bring crates for vendors to fill :: Twenty crates in the warehouse.",
        "Thank participating vendors on social media :: Tag each farm.",
    ]),
    ("Restock cleaning supplies", "We're out of sanitizer, paper towels and trash bags in both the kitchen and the warehouse.", "resolved", [
        "Make a cleaning supply checklist :: Kitchen, bathrooms, warehouse.",
        "Order supplies from the wholesale club :: Use the pantry membership card.",
        "Set a reorder point for each supply :: When to buy more.",
    ]),
    ("Free tax-help clinic for clients", "Free tax prep could get our clients hundreds in refunds. The VITA program needs a site.", "open", [
        "Apply to be a VITA site :: The deadline is in December.",
        "Recruit volunteers for VITA training :: IRS certification is online.",
        "Reserve the meeting room on Tuesday evenings :: February through April.",
        "Make flyers about free tax help :: List the documents to bring.",
    ]),
    ("Break room fridge cleanout policy", "The volunteer break room fridge has mystery containers from months ago.", "resolved", [
        "Clean out the break room fridge :: Everything unlabeled goes.",
        "Post a 'label your food' rule on the fridge :: Name and date.",
        "Pick a Friday cleanout schedule :: Rotate between shift leads.",
    ]),
    ("Emergency boxes for apartment fire families", "A fire on Elm Street displaced 11 families. The Red Cross asked if we can help with food.", "in_progress", [
        "Pack 11 emergency food boxes :: Three days of food, easy to prepare.",
        "Deliver boxes to the Red Cross shelter :: At the Lincoln Rec Center.",
        "Collect sizes for clothing needs :: Coordinate with the coat drive.",
        "Follow up with families after two weeks :: Offer regular pantry enrollment.",
    ]),
    ("Translate the client survey", "Our annual client survey only exists in English. We need Spanish, Vietnamese and Arabic versions.", "open", [
        "Find volunteer translators :: One per language, plus someone to check.",
        "Translate the survey into Spanish :: Ten questions.",
        "Translate the survey into Vietnamese :: Ten questions.",
        "Translate the survey into Arabic :: Ten questions, right-to-left layout.",
        "Print the surveys in all four languages :: 100 copies each.",
    ]),
    ("Bike repair clinic for delivery volunteers", "Several volunteers deliver by bike. Their bikes need tune-ups before winter.", "open", [
        "Ask the bike co-op to run a repair clinic :: They offered last year.",
        "Collect a list of bikes that need repair :: Name, problem, size.",
        "Buy lights and reflectors for winter riding :: Safety first in the dark.",
    ]),
    ("Kids' book corner in the waiting area", "Kids get bored waiting with their parents. The library offered free used books.", "open", [
        "Pick up donated books from the library :: Two boxes, picture books and early readers.",
        "Build or buy a small bookshelf :: Low enough for kids.",
        "Add a sign that says 'Take a book, keep a book' :: Both languages.",
    ]),
    ("Wheelchair ramp handrail is loose", "The handrail on the front ramp wobbles. It's a fall risk.", "in_progress", [
        "Tighten the handrail bolts :: Bring a socket set.",
        "Check if the ramp meets ADA guidelines :: Slope and rail height.",
        "Report the handrail to the landlord in writing :: Email with photos.",
    ]),
    ("Monthly newsletter", "Our donor newsletter hasn't gone out since September.", "open", [
        "Write the December newsletter :: Holiday drives, volunteer spotlight, stats.",
        "Collect photos for the newsletter :: From the last two months.",
        "Clean up the newsletter email list :: Remove bounced addresses.",
        "Send the newsletter on the first Tuesday :: Best open rates.",
    ]),
    ("Summer meals planning", "Summer meals for kids takes months of planning. The USDA application opens in January.", "open", [
        "Review last summer's meal numbers :: Daily averages by site.",
        "Pick summer meal sites :: Park, library and Riverside Apartments.",
        "Start the USDA summer meals application :: Opens January 15.",
        "Find a kitchen partner for summer meals :: School district or church.",
    ]),
    ("Inventory spreadsheet out of sync", "The inventory sheet says we have 300 cans of beans. The shelf has about 40.", "open", [
        "Do a full inventory count :: Saturday after distribution closes.",
        "Fix the inventory spreadsheet formulas :: The totals column is broken.",
        "Train shift leads to log stock removals :: Every time stock leaves the shelf.",
        "Compare the count against the sheet weekly :: Spot-check five items.",
    ]),
    ("Church kitchen agreement renewal", "Our agreement to use the St. Mark's kitchen ends December 31.", "open", [
        "Meet with the St. Mark's facilities committee :: Second Tuesday of the month.",
        "Review the old kitchen agreement for changes :: Insurance clause especially.",
        "Get the renewed agreement signed :: By the board president.",
    ]),
    ("Background checks for new delivery drivers", "Our insurance now requires background checks for anyone delivering to clients' homes.", "in_progress", [
        "Pick a background check provider :: Compare price per check.",
        "Send background check consent forms to drivers :: All current drivers too.",
        "Track background check results :: Confidential, office only.",
        "Update the driver handbook :: Add the new requirement.",
    ]),
    ("Fresh produce cooler donation", "A grocery store is replacing its display cooler and offered us the old one.", "open", [
        "Measure the doorway and space for the cooler :: It's about 6 feet wide.",
        "Arrange a moving truck for the cooler :: Needs a liftgate.",
        "Have an electrician check the outlet :: The cooler needs a dedicated circuit.",
    ]),
    ("Teen cooking class series", "Teens from client families asked to learn to cook with pantry staples.", "open", [
        "Plan four cooking class menus :: Using only pantry staples.",
        "Find a volunteer chef instructor :: The culinary school might help.",
        "Buy aprons and basic knives :: For 10 students.",
        "Make sign-up flyers for teens :: Ages 13 to 18.",
    ]),
    ("Lost and found is overflowing", "Two bins of forgotten jackets, water bottles and phone chargers.", "resolved", [
        "Sort the lost and found bins :: Keep only the last 30 days.",
        "Donate unclaimed clothing to the coat drive :: Wash it first.",
        "Post a 30-day lost and found policy :: By the front desk.",
    ]),
    ("Fire extinguisher inspection", "Annual fire extinguisher inspection is overdue. The fire marshal visits next month.", "open", [
        "Book the fire extinguisher inspection :: FireSafe Co. did it last year.",
        "Check that exit signs light up :: Press the test button on each.",
        "Clear boxes away from fire exits :: Back hallway especially.",
    ]),
    ("Thanksgiving community dinner seating", "We expect 200 guests for the community dinner but the hall seats 150.", "in_progress", [
        "Plan two dinner seatings :: 12:00 and 1:30.",
        "Rent 10 extra tables and 60 chairs :: From Party Time Rentals.",
        "Recruit servers and greeters for the dinner :: 25 volunteers per seating.",
        "Arrange takeout plates for people who can't stay :: Foil containers.",
        "Set up a kids' activity table :: Coloring sheets and crayons.",
    ]),
    ("Holiday hours announcement", "Clients need to know our holiday schedule at least two weeks ahead.", "open", [
        "Confirm the holiday schedule with the board :: Closed Dec 24, 25 and Jan 1.",
        "Post holiday hours on the door and website :: Both languages.",
        "Text holiday hours to clients who opted in :: Through the texting service.",
    ]),
    ("Diabetes-friendly food boxes", "The clinic down the street refers diabetic patients who need low-sugar options.", "open", [
        "Make a diabetes-friendly box list with the clinic dietitian :: Whole grains, low sodium, no added sugar.",
        "Set aside a shelf for diabetes-friendly items :: Mark it clearly.",
        "Pack 20 diabetes-friendly boxes a week :: Wednesday afternoons.",
        "Get recipe cards from the dietitian :: Simple meals from box contents.",
    ]),
    ("Bottled water for the warming center", "The city opened a warming center on cold nights and asked us for water and snacks.", "open", [
        "Deliver 20 cases of water to the warming center :: Back entrance, ask for Luis.",
        "Pack 100 snack bags for the warming center :: Granola bars, crackers, fruit cups.",
        "Set up a weekly warming center restock :: Every Monday through March.",
    ]),
    ("Board meeting prep for December", "December board meeting is where we approve next year's budget.", "open", [
        "Draft next year's budget :: Treasurer and director together.",
        "Prepare the program stats slides :: Households, pounds, volunteer hours.",
        "Send the board packet a week early :: Agenda, budget and minutes.",
        "Book the meeting room and video call :: Two board members join remotely.",
    ]),
]

COMMENTS = [
    "I can take care of this Thursday after work.",
    "Started on this. About halfway done.",
    "Called them and left a voicemail. Will try again tomorrow.",
    "Done! Photos are in the shared Drive folder.",
    "Do we have a budget for this, or should I ask the treasurer?",
    "I picked up the supplies. Receipt is in the office envelope.",
    "Can someone cover this for me Saturday? Family thing came up.",
    "Talked to the manager. They said yes!",
    "This is taking longer than expected. Pushing to next week.",
    "Heads up: the side door is locked, use the loading dock.",
    "Thanks everyone, this went really well.",
    "I've got a truck if anyone needs help hauling.",
    "Waiting to hear back before I can finish this.",
    "My daughter's school can help with this too.",
    "Updated the shared sheet with today's numbers.",
]


# ---------------------------------------------------------------- REST helpers
def call(url, body=None, token=None, method=None):
    req = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(),
                                 method=method or ("POST" if body is not None else "GET"))
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        raw = json.load(e)
        err = raw[0]["error"] if isinstance(raw, list) else raw["error"]
        return {"error": err}


def sign_in(email):
    body = {"email": email, "password": PASSWORD, "returnSecureToken": True}
    return call(f"{AUTH}:signInWithPassword?key={API_KEY}", body)


def sign_up_or_in(email):
    body = {"email": email, "password": PASSWORD, "returnSecureToken": True}
    r = call(f"{AUTH}:signUp?key={API_KEY}", body)
    if "error" in r and r["error"]["message"] == "EMAIL_EXISTS":
        return sign_in(email)
    return r


def val(v):
    if v is None:
        return {"nullValue": None}
    if isinstance(v, str):
        return {"stringValue": v}
    raise TypeError(v)


def create(token, collection, doc_id, fields):
    """Create one doc with createdAt = server time. Returns 'created', 'exists' or an error."""
    write = {
        "update": {"name": f"{DOCS}/{collection}/{doc_id}", "fields": {k: val(v) for k, v in fields.items()}},
        "updateTransforms": [{"fieldPath": "createdAt", "setToServerValue": "REQUEST_TIME"}],
        "currentDocument": {"exists": False},
    }
    r = call(f"{BASE}:commit", {"writes": [write]}, token)
    if "error" not in r:
        return "created"
    status = r["error"].get("status")
    # FAILED_PRECONDITION / ALREADY_EXISTS = already seeded. The rules can also refuse a write to an
    # existing doc (update rules apply), so check whether it's there before calling it an error.
    if status in ("FAILED_PRECONDITION", "ALREADY_EXISTS"):
        return "exists"
    got = call(f"{BASE}/{collection}/{doc_id}", token=token)
    if "error" not in got:
        return "exists"
    return f"ERROR {status}: {r['error'].get('message')}"


def list_all(token, collection):
    out, page = [], None
    while True:
        url = f"{BASE}/{collection}?pageSize=300" + (f"&pageToken={page}" if page else "")
        r = call(url, token=token)
        if "error" in r:
            raise SystemExit(f"Can't list {collection}: {r['error']}")
        out += r.get("documents", [])
        page = r.get("nextPageToken")
        if not page:
            return out


def plain(doc):
    f = doc.get("fields", {})
    return {"id": doc["name"].rsplit("/", 1)[1],
            **{k: next(iter(v.values())) for k, v in f.items()}}


def due(offset_days):
    return (TODAY + timedelta(days=offset_days)).isoformat()


# ---------------------------------------------------------------- report
def report(token):
    members = [plain(d) for d in list_all(token, "members")]
    issues = [plain(d) for d in list_all(token, "issues")]
    tasks = [plain(d) for d in list_all(token, "tasks")]
    comments = list_all(token, "comments")
    print(f"\nDatabase now has: {len(members)} members, {len(issues)} issues, "
          f"{len(tasks)} tasks, {len(comments)} task comments")
    per = defaultdict(list)
    for t in tasks:
        if t.get("assigneeId"):
            per[t["assigneeId"]].append(t.get("issueId"))
    short = 0
    for m in sorted(members, key=lambda m: m.get("name", "")):
        n, k = len(per[m["id"]]), len(set(per[m["id"]]))
        flag = "" if n >= 10 and k >= 5 else "   <-- below target"
        short += bool(flag)
        print(f"  {m.get('name', '?'):18} {n:3} tasks across {k:2} issues{flag}")
    print("All members meet 10 tasks / 5 issues." if not short else f"{short} member(s) below target.")


# ---------------------------------------------------------------- main
def main():
    check_only = "--check" in sys.argv

    print("Signing in demo members...")
    accounts = {}  # uid -> {"token", "name", "email"}
    for email in OLD_DEMO_EMAILS:
        a = sign_in(email)
        if "error" in a:
            print(f"  skip {email}: {a['error']['message']} (still gets tasks, just won't author any)")
            continue
        accounts[a["localId"]] = {"token": a["idToken"], "email": a["email"]}

    any_token = next(iter(accounts.values()))["token"] if accounts else None
    if check_only:
        if not any_token:
            raise SystemExit("No demo account could sign in.")
        return report(any_token)

    for name, phone in NEW_MEMBERS:
        email = name.split()[0].lower() + "@example.com"
        a = sign_up_or_in(email)
        if "error" in a:
            print(f"  FAIL {email}: {a['error']['message']}")
            continue
        uid, tok = a["localId"], a["idToken"]
        accounts[uid] = {"token": tok, "email": a["email"]}
        res = create(tok, "members", uid, {"name": name, "email": a["email"], "phone": phone})
        print(f"  member {name:16} {res}")

    token = next(iter(accounts.values()))["token"]
    members = [plain(d) for d in list_all(token, "members")]
    member_ids = sorted(m["id"] for m in members)
    authors = [uid for uid in member_ids if uid in accounts]  # people we can act as
    print(f"{len(members)} members in the database, {len(authors)} can author seed data.")

    # ---- issues: owners rotate through everyone who can sign in
    print("Creating issues...")
    issue_rows = []
    for i, (title, desc, status, task_lines) in enumerate(ISSUES, start=1):
        owner = authors[i % len(authors)]
        issue_id = f"seed-issue-{i:03}"
        fields = {"title": title, "description": desc, "status": status, "ownerId": owner}
        if i % 3:  # two thirds of issues have a due date
            fields["dueDate"] = due(random.randint(-10, 60))
        res = create(accounts[owner]["token"], "issues", issue_id, fields)
        if res.startswith("ERROR"):
            print(f"  {issue_id} {res}")
        issue_rows.append({"id": issue_id, "owner": owner, "status": status,
                           "tasks": [line.split(" :: ") for line in task_lines]})
    print(f"  {len(issue_rows)} issues ready")

    # ---- tasks: give every member 2 tasks in each of 5 different issues (10 tasks, 5 issues),
    # using each issue's own task list first, then follow-up tasks if an issue runs out.
    slots = []  # (issue_row, index) still unassigned
    for row in issue_rows:
        slots += [(row, k) for k in range(len(row["tasks"]))]
    free = defaultdict(list)
    for row, k in slots:
        free[row["id"]].append(k)
    extra_count = defaultdict(int)
    assignment = {}  # (issue_id, k) -> assignee
    extras = []  # (issue_row, title, desc, assignee)
    order = member_ids[:]
    random.shuffle(order)
    for idx, uid in enumerate(order):
        # pick 5 issues, preferring ones with the most free tasks so the spread stays even
        ranked = sorted(issue_rows, key=lambda r: (-len(free[r["id"]]), (int(r["id"][-3:]) * 7 + idx * 13) % 61))
        for row in ranked[:5]:
            for _ in range(2):
                if free[row["id"]]:
                    assignment[(row["id"], free[row["id"]].pop(0))] = uid
                else:
                    extra_count[row["id"]] += 1
                    base_title, base_desc = random.choice(row["tasks"])
                    extras.append((row, f"Follow-up: {base_title[0].lower()}{base_title[1:]}",
                                   f"Second round. {base_desc}", uid))

    print("Creating tasks...")
    made = 0
    task_ids = []  # (task_id, assignee, issue_owner)

    def status_for(issue_status, assigned):
        if not assigned:
            return "todo"
        if issue_status == "resolved":
            return "done"
        return random.choices(["todo", "doing", "done"], [5, 3, 2])[0]

    def write_task(row, task_id, title, desc, assignee):
        nonlocal made
        fields = {"issueId": row["id"], "title": title, "description": desc,
                  "status": status_for(row["status"], assignee is not None),
                  "assigneeId": assignee, "createdBy": row["owner"]}
        if random.random() < 0.7:
            fields["dueDate"] = due(random.randint(-14, 45))
        res = create(accounts[row["owner"]]["token"], "tasks", task_id, fields)
        if res.startswith("ERROR"):
            print(f"  {task_id} {res}")
        else:
            made += 1
            task_ids.append((task_id, assignee, row["owner"]))

    for row in issue_rows:
        for k, (title, desc) in enumerate(row["tasks"], start=1):
            write_task(row, f"{row['id'].replace('issue', 'task')}-{k}", title, desc,
                       assignment.get((row["id"], k - 1)))
    for n, (row, title, desc, uid) in enumerate(extras, start=1):
        write_task(row, f"{row['id'].replace('issue', 'task')}-x{n}", title, desc, uid)
    print(f"  {made} tasks ready ({len(extras)} follow-ups)")

    # ---- comments: about 40% of assigned tasks get a note from the assignee or the issue owner
    print("Creating comments...")
    c = 0
    for n, (task_id, assignee, owner) in enumerate(task_ids, start=1):
        if assignee is None or random.random() > 0.4:
            continue
        author = assignee if assignee in accounts else owner
        res = create(accounts[author]["token"], "comments", f"seed-comment-{n:03}",
                     {"taskId": task_id, "authorId": author, "text": random.choice(COMMENTS)})
        if res.startswith("ERROR"):
            print(f"  seed-comment-{n:03} {res}")
        else:
            c += 1
    print(f"  {c} comments ready")

    report(token)


if __name__ == "__main__":
    main()
