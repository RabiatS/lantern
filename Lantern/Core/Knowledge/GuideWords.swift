import Foundation

/// The words people use for each passage when the passage uses others: "out of
/// gas" for fuel, "aquaplaning" for skids. They only help find the page
/// and are never shown or given to the model. Keyed by guide and heading; a
/// test checks that every key still matches one.
nonisolated enum GuideWords {
    static func words(for passage: Passage) -> String {
        table[passage.guide]?[passage.title] ?? ""
    }

    static let table: [Guide: [String: String]] = [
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
            "Water": "water drink drinking thirsty thirst dehydrated purify boil filter stream safe clean",
            "Heat and sun": "heat hot sun sunburn desert",
            "Lightning": "lightning thunder thunderstorm storm",
            "Rivers and water crossings": "river stream cross crossing current ford swim",
            "Night": "night dark headlamp flashlight torch",
            "Animals": "animal bear snake wolf cougar mountain lion moose dog boar attack",
            "Finding direction": "north south east west compass direction navigate stars sun map",
            "Before you go next time": "plan prepare pack before trip",
        ],
    ]
}
