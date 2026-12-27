import Foundation

/// The words people use for each passage when the passage uses others: "stung"
/// for bites and stings, "out of gas" for fuel. They only help find the page
/// and are never shown or given to the model. Keyed by guide and heading; a
/// test checks that every key still matches one.
nonisolated enum GuideWords {
    static func words(for passage: Passage) -> String {
        table[passage.guide]?[passage.title] ?? ""
    }

    static let table: [Guide: [String: String]] = [
        .firstAid: [
            "Severe bleeding": "blood bleeding everywhere gushing pouring spurting deep cut gash slashed stabbed knife wound tourniquet",
            "Minor cuts and scrapes": "scraped scrape scratch scratched graze grazed knee small cut paper splinter blister",
            "Unresponsive and not breathing normally: CPR": "collapsed cpr pulse heartbeat drowned drowning gasping stopped breathing dead lifeless aed defibrillator",
            "Unresponsive but breathing: recovery position": "unconscious passed out drunk will not wake asleep still breathing",
            "Choking": "choke choked food stuck throat heimlich airway blocked swallowed",
            "Burns and scalds": "burn burned burnt scald boiling touched hot pan water oil steam iron stove oven fire kettle spilled",
            "Broken bones and dislocations": "fracture fractured broke broken bone arm leg wrist bent wrong dislocated shoulder snapped",
            "Sprains and strains": "sprain sprained twisted rolled ankle pulled muscle swollen wrist",
            "Head injury": "hit head banged bumped concussion knocked out fell skull",
            "Stroke: FAST": "face droop drooping slurred speech numb one side arm weak",
            "Heart attack": "chest pain tight tightness pressure arm jaw crushing",
            "Severe allergic reaction: anaphylaxis": "allergic allergy nuts peanut epipen adrenaline throat swelling swollen tongue lips hives",
            "Seizure": "fit fitting convulsion convulsing epilepsy epileptic jerking shaking",
            "Shock": "pale clammy cold sweaty grey weak pulse",
            "Fainting": "faint fainted passed out lightheaded blacked",
            "Hypothermia": "freezing froze frozen lake ice fell in shivering too cold icy water",
            "Heat exhaustion and heat stroke": "heatstroke sunstroke overheated too hot sun sweating dizzy",
            "Nosebleed": "nose nosebleed bloody bleeding",
            "Bites and stings": "bit bitten bite sting stung bee wasp dog snake spider tick jellyfish insect",
            "Eye injury": "eye eyes dust chemical splash splashed something in",
            "Poisoning and overdose": "poison swallowed drank bleach pills tablets overdose overdosed medicine chemical too many fumes",
            "Diabetic emergency": "diabetic diabetes blood sugar low shaky shaking insulin hypo",
            "Asthma attack": "asthma inhaler wheezing wheeze",
        ],
        .roadside: [
            "First: get safe": "crash accident hit pull over motorway freeway highway shoulder broke down breakdown",
            "Calling for help with no signal": "no signal service bars reception call phone sos",
            "Car will not start: work through it": "start starting clicking crank ignition key turns engine wont",
            "Jump start": "dead flat battery jump jumper cables leads boost",
            "Flat tire": "flat tire tyre puncture punctured blowout wheel spare nail change",
            "Warning lights": "dashboard warning light symbol oil battery engine check red amber",
            "Overheating": "overheat overheated steam smoke hood bonnet coolant radiator temperature hot boiling",
            "Out of fuel": "ran out gas petrol gasoline diesel fuel empty tank",
            "Stuck in snow, mud or sand": "stuck snow mud sand ditch spinning wheels ice dig",
            "Locked out": "locked keys inside key lost",
            "Brakes fail while driving": "brake brakes failed failing working stop pedal floor soft",
            "Skids and hydroplaning": "aquaplaning skid skidding slide sliding slipping hydroplaning aquaplane ice wet rain",
            "Waiting for help": "waiting tow truck night alone stranded",
            "Breakdown kit worth carrying": "kit pack carry prepare",
        ],
        .outdoors: [
            "Lost: stop": "lost find trail path way back disoriented",
            "Calling for help": "no signal bars satellite call phone emergency",
            "Signaling": "signal signalling help rescuers rescue seen helicopter whistle sos flag flare noticed found",
            "Shelter and warmth first": "shelter build sleep tonight freezing warm fire campfire start cold tent",
            "Hypothermia": "shivering freezing confused slurring soaked numb",
            "Water": "water drink drinking thirsty thirst dehydrated purify boil filter stream safe clean",
            "Heat and sun": "heat hot sun sunburn sunstroke desert dizzy",
            "Lightning": "lightning thunder thunderstorm storm",
            "Rivers and water crossings": "river stream cross crossing current ford swim",
            "Night": "night dark headlamp flashlight torch",
            "Injuries on the trail": "injured hurt ankle twisted sprained broken leg blister fell cut bleeding",
            "Animals": "animal bear snake wolf cougar mountain lion moose dog boar attack",
            "Finding direction": "north south east west compass direction navigate stars sun map",
            "Before you go next time": "plan prepare pack before trip",
        ],
    ]
}
