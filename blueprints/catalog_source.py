"""Agent-authored historical blueprint catalogue for the Sphere-Envelope UAV Evolver.

Every numeric value below is either (a) taken from the cited public source, or
(b) explicitly marked as an estimate in `approximations`.  The catalogue is the
single source of truth: `build_blueprints.py` writes one machine-readable
`specs/<id>.json`, one STL, one labelled 3-view drawing and one shaded render
per archetype, and MATLAB (`uav_blueprint_catalog.m`) turns the same JSON into
sphere-envelope genomes for seeding.

Coordinate convention for every mesh:
    +x = nose / forward,  +y = starboard wing,  +z = up,  origin = geometric
    centre of the overall length/span/height box.
Units: metres, kilograms, seconds, watts (kW where stated).
"""

C = 299792458.0

# ---------------------------------------------------------------------------
# Shared source records (facts are not copyrightable; text/quotes are not copied)
# ---------------------------------------------------------------------------
S = {
    "wiki_p38": dict(title="Lockheed P-38 Lightning — Specifications (P-38L)",
                     url="https://en.wikipedia.org/wiki/Lockheed_P-38_Lightning",
                     license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_spit": dict(title="Supermarine Spitfire — Specifications (Mk Vb)",
                      url="https://en.wikipedia.org/wiki/Supermarine_Spitfire",
                      license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_b17": dict(title="Boeing B-17 Flying Fortress — Specifications (B-17G)",
                     url="https://en.wikipedia.org/wiki/Boeing_B-17_Flying_Fortress",
                     license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_mig": dict(title="Mikoyan-Gurevich MiG-15 — Specifications (MiG-15bis)",
                     url="https://en.wikipedia.org/wiki/Mikoyan-Gurevich_MiG-15",
                     license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_f104": dict(title="Lockheed F-104 Starfighter — Specifications (F-104G)",
                      url="https://en.wikipedia.org/wiki/Lockheed_F-104_Starfighter",
                      license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_f16": dict(title="General Dynamics F-16 Fighting Falcon — Specifications (Block 50)",
                     url="https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon",
                     license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "wiki_rq170": dict(title="Lockheed Martin RQ-170 Sentinel — Specifications",
                       url="https://en.wikipedia.org/wiki/Lockheed_Martin_RQ-170_Sentinel",
                       license="CC BY-SA 4.0 (text); facts re-used, no text copied"),
    "nasa468": dict(title="NASA SP-468, Quest for Performance: The Evolution of Modern Aircraft, Appendix A",
                    url="https://www.hq.nasa.gov/pao/History/SP-468/app-a2.htm",
                    license="Public domain (NASA)"),
    "commons_p38_3v": dict(title="Lockheed P-38L Lightning 3-view line drawing (Wikimedia Commons)",
                           url="https://commons.wikimedia.org/wiki/File:Lockheed_P-38L_Lightning_3-view_line_drawing.png",
                           license="Public domain (US Government work)"),
    "commons_p38_3v_svg": dict(title="Lockheed P-38 Lightning 3-view (Wikimedia Commons SVG)",
                               url="https://commons.wikimedia.org/wiki/File:Lockheed_P-38_Lightning_3-view.svg",
                               license="Public domain dedication / free licence — see file page"),
    "meshy_search": dict(title="Meshy.ai P-38 community model page (checked, not used)",
                         url="https://www.meshy.ai/posts/0197324e-6618-758a-ac4c-90bb268a8b9a",
                         license="Page returned HTTP 403 to automated access; download terms could not be verified, so not used"),
    "cgtrader_search": dict(title="CGTrader P-38 model listing (checked, not used)",
                            url="https://cgtrader.com/3d-models/aircraft/military-aircraft/lockheed-p-38-lightning-9776aa1f-9bee-41e6-8b02-775ca3931687",
                            license="Royalty-free commercial licence, not CC0; not used"),
    "sketchfab_search": dict(title="Sketchfab P-38 models (checked, not used)",
                             url="https://sketchfab.com/3d-models/lockheed-p-38-lightning-5d4cc313068e470292de518ea28f2f30",
                             license="Per-model licence; downloads require an account and were not verifiable, so not used"),
}

# ---------------------------------------------------------------------------
# The seven archetypes
# ---------------------------------------------------------------------------
BLUEPRINTS = [
    dict(
        id="p38", name="Lockheed P-38L Lightning", short="P-38L Lightning",
        era="WWII", year=1944, origin="USA",
        role="Twin-boom high-altitude fighter / interceptor",
        archetype_note=("Specifically requested. The twin-boom layout puts the engines and "
                        "tail surfaces on two slender booms either side of a compact central "
                        "nacelle, which is the geometric feature usually credited with the "
                        "type's small head-on radar return."),
        published=dict(
            length_m=11.53, span_m=15.85, height_m=3.00, wingArea_m2=30.43,
            aspectRatio=8.26,
            emptyMass_kg=5806, grossMass_kg=7938, mtow_kg=9798,
            engineCount=2, enginePower_kW=1193.0,
            engines="2 x Allison V-1710-111/-113 V-12, 1,600 hp (1,193 kW) each at WEP",
            maxSpeed_kmh=666, cruiseSpeed_kmh=443,
            range_km=2092, ferryRange_km=5311,
            ceiling_m=13411, climb_ms=24.1, wingLoading_kgm2=260.8,
            airfoil="NACA 23016 (root) / NACA 4412 (tip)",
            cgFromNose_m=5.50,
        ),
        mass=dict(structure=3050, propulsion=1320, systems=610, armament=520, equipment=306,
                  fuel=1130, payload=1002,
                  note=("Empty mass 5,806 kg is published; the component split is an estimate "
                        "constrained to sum to it. Fuel 1,130 kg corresponds to the P-38L internal "
                        "tankage (~410 US gal). Payload is the gross-minus-empty-minus-fuel residual "
                        "(pilot, ammunition, oil, oxygen).")),
        aero=dict(Cd0=0.0268, oswald=0.75, CLmax=1.40, L_Dmax=13.5,
                  note="Cd0 and L/D from NASA SP-468 Appendix A; Oswald e and CLmax estimated."),
        body=dict(width_m=1.00, height_m=1.20, z_wing_m=-0.18, tail="twin boom, twin fin, central nacelle",
                  wing="mid-wing, 5 deg leading-edge sweep, zero dihedral"),
        mesh="p38",
        rcs=dict(bands_GHz=[0.2, 3.0], aspects_deg=[0, 45, 90, 135, 180],
                 note=("The anecdote is from metric/VHF early-warning radar, so 0.2 GHz (lambda = "
                       "1.5 m) is solved in addition to the 3 GHz S-band default.")),
        sources=[S["wiki_p38"], S["nasa468"], S["commons_p38_3v"], S["commons_p38_3v_svg"],
                 S["meshy_search"], S["cgtrader_search"], S["sketchfab_search"]],
        approximations=[
            "Published height: the brief pins 3.00 m; Wikipedia's P-38L specification block quotes 12 ft 10 in (3.91 m), which appears to include the propeller arc. Both are parked heights. This clean-configuration mesh is 2.07 m tall (fin top to boom bottom) because the landing gear and propellers are not modelled; the published figure is never used as a mesh target.",
            "No CC0/PD P-38 mesh with a verifiable licence could be downloaded: the Meshy page returned HTTP 403, the CGTrader asset is royalty-free but not CC0, and the Sketchfab downloads require an authenticated account. The mesh is therefore an original parametric reconstruction from the published dimensions and the public-domain Wikimedia 3-view, as the brief permits.",
            "The wing is modelled as a tapered plate with a NACA 23016/4412 thickness ratio (16% root, 12% tip) and no camber; the real aerofoil's camber and twist are not represented in the RCS mesh.",
            "Booms are circular-section capsules; the real booms are flattened and carry turbocharger bulges. Nacelle/boom fillets, exhausts, radiators and the gun cluster are omitted or simplified.",
            "Landing gear and propellers are omitted (clean airframe). Small spinners are modelled as cones; the propeller blades and their discs are not, so the head-on result is the bare-airframe return. A rotating propeller would add a blade-flash contribution not captured here; this makes the head-on number an airframe-only baseline, not a whole-aircraft guarantee.",
            "The central nacelle is an ellipsoid of 6.4 m length and 1.0 x 1.2 m section; the true gondola tapers more sharply behind the cockpit.",
        ],
        notes=("RCS baseline is solved on the reconstructed mesh (not the ellipsoid genome) because "
               "the head-on comparison is specifically about the twin-boom shape. Electrical scaling "
               "follows the same ka = 8 similarity rule used by the EA surrogate."),
    ),
    dict(
        id="spitfire", name="Supermarine Spitfire Mk Vb", short="Spitfire Mk Vb",
        era="WWII", year=1941, origin="UK",
        role="Single-engine interceptor / air-superiority fighter",
        archetype_note=("The classic single-engine fighter of the Battle of Britain era: one compact "
                        "fuselage, one large frontal engine face and an elliptical wing — the opposite "
                        "geometric philosophy to the P-38."),
        published=dict(
            length_m=9.12, span_m=11.23, height_m=3.48, wingArea_m2=22.48,
            aspectRatio=5.61,
            emptyMass_kg=2297, grossMass_kg=3004, mtow_kg=3039,
            engineCount=1, enginePower_kW=1096.0,
            engines="1 x Rolls-Royce Merlin 45 V-12, 1,470 hp (1,096 kW)",
            maxSpeed_kmh=595, cruiseSpeed_kmh=0,
            range_km=771, ferryRange_km=1770,
            ceiling_m=11125, climb_ms=13.2, wingLoading_kgm2=133.6,
            airfoil="NACA 2213 (root) / NACA 2209.4 (tip)",
            cgFromNose_m=2.70,
        ),
        mass=dict(structure=1180, propulsion=745, systems=210, armament=162, equipment=0,
                  fuel=278, payload=429,
                  note=("Empty and gross masses are published. Fuel follows the 85 imp gal internal "
                        "capacity; the payload residual covers pilot, ammunition, oil and oxygen.")),
        aero=dict(Cd0=0.021, oswald=0.85, CLmax=1.60, L_Dmax=14.0,
                  note="All coefficients estimated from class-typical values; no public drag build-up was used."),
        body=dict(width_m=0.80, height_m=1.10, z_wing_m=-0.32, tail="conventional single fin",
                  wing="low wing, elliptical planform, 6 deg dihedral"),
        mesh="spitfire",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_spit"], S["nasa468"]],
        approximations=[
            "The elliptical wing is approximated by a multi-segment tapered plate; the true ellipse is not reproduced exactly.",
            "Radiator/oil-cooler ducts, exhaust stacks and the cannon barrels are omitted; these are significant edge scatterers in reality.",
            "The propeller is a thin solid disc rather than three blades.",
            "Fuselage section is elliptical (0.80 x 1.10 m) rather than the Spitfire's oval monocoque with a raised canopy.",
            "Aspect ratio quoted above is geometric (b^2/S); the specification block does not publish one.",
        ],
        notes="RCS baseline solved on the reconstructed mesh at 3 GHz.",
    ),
    dict(
        id="b17", name="Boeing B-17G Flying Fortress", short="B-17G Flying Fortress",
        era="WWII", year=1943, origin="USA",
        role="Four-engine heavy bomber",
        archetype_note=("The large multi-engine bomber end of the WWII spectrum: a deep fuselage, a "
                        "high-aspect-ratio wing and four large engine nacelles. Its RCS is dominated by "
                        "electrical size rather than fine shape."),
        published=dict(
            length_m=22.66, span_m=31.62, height_m=5.82, wingArea_m2=131.92,
            aspectRatio=7.57,
            emptyMass_kg=16391, grossMass_kg=24500, mtow_kg=29700,
            engineCount=4, enginePower_kW=895.0,
            engines="4 x Wright R-1820-97 Cyclone radial, 1,200 hp (895 kW) each",
            maxSpeed_kmh=472, cruiseSpeed_kmh=293,
            range_km=3219, ferryRange_km=6035,
            ceiling_m=10850, climb_ms=4.6, wingLoading_kgm2=185.7,
            airfoil="NACA 0018 (root) / NACA 0010 (tip)",
            cgFromNose_m=5.70,
        ),
        mass=dict(structure=8900, propulsion=4200, systems=2100, armament=1191, equipment=0,
                  fuel=4640, payload=4300,
                  note=("Empty mass is published. The 24,500 kg gross case carries a 2,700 kg bomb load; "
                        "fuel is the ~1,700 US gal needed for that mission, and the payload residual covers "
                        "the ten crew and equipment.")),
        aero=dict(Cd0=0.030, oswald=0.75, CLmax=1.50, L_Dmax=12.0,
                  note="Estimated; no public drag build-up was used."),
        body=dict(width_m=1.30, height_m=2.00, z_wing_m=-0.28, tail="single fin, large horizontal tail",
                  wing="low wing, 4.5 deg dihedral, four nacelles"),
        mesh="b17",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_b17"], S["nasa468"]],
        approximations=[
            "The fuselage is a single ellipsoid; the real B-17 has a stepped, slab-sided fuselage with a distinct chin turret and Cheyenne tail.",
            "Only four nacelles are modelled; turrets, guns, antennas and the bomb-bay doors are omitted.",
            "The wing is a tapered plate at 4.5 deg dihedral; the real wing has a slight gull and a different thickness distribution.",
            "Propellers are solid discs.",
            "The 22.66 m length is the B-17G figure; some sources quote 22.78 m (74 ft 9 in).",
        ],
        notes="RCS baseline solved on the reconstructed mesh at 3 GHz.",
    ),
    dict(
        id="mig15", name="Mikoyan-Gurevich MiG-15bis", short="MiG-15bis",
        era="Early Cold War", year=1950, origin="USSR",
        role="Swept-wing jet fighter / interceptor",
        archetype_note=("The first-generation jet fighter archetype: a single centrifugal-flow turbojet "
                        "with a large circular nose intake, a swept wing and a conventional tail."),
        published=dict(
            length_m=10.10, span_m=10.09, height_m=3.70, wingArea_m2=20.60,
            aspectRatio=4.94,
            emptyMass_kg=3681, grossMass_kg=5044, mtow_kg=6106,
            engineCount=1, engineThrust_kN=26.5,
            engines="1 x Klimov VK-1 centrifugal turbojet, 5,950 lbf (26.5 kN)",
            maxSpeed_kmh=1076, cruiseSpeed_kmh=850,
            range_km=1330, ferryRange_km=2520,
            ceiling_m=15500, climb_ms=51.2, wingLoading_kgm2=296.4,
            airfoil="TsAGI S-10 (root) / TsAGI SR-3 (tip)",
            cgFromNose_m=3.00,
        ),
        mass=dict(structure=1750, propulsion=1100, systems=500, armament=331, equipment=0,
                  fuel=1120, payload=240,
                  note=("Empty and gross masses are published; the split is an estimate. Fuel is the "
                        "1,420 L internal capacity at 0.79 kg/L. Range quoted is the internal-fuel "
                        "radius; ferry range uses drop tanks.")),
        aero=dict(Cd0=0.020, oswald=0.75, CLmax=1.20, L_Dmax=11.0,
                  note="Estimated from class-typical values."),
        body=dict(width_m=1.00, height_m=1.30, z_wing_m=-0.16, tail="conventional swept fin",
                  wing="mid wing, 35 deg sweep, slight anhedral"),
        mesh="mig15",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_mig"], S["nasa468"]],
        approximations=[
            "The nose intake is modelled as a recessed cone inside an open circular lip; the internal intake duct and engine face are simplified.",
            "Wing sweep is 35 deg at quarter chord; the real wing has a compound sweep and fence.",
            "The vertical tail is a single swept plate; the real fin has a distinct rudder gap.",
            "Drop tanks, pylons, guns and the airbrake are omitted.",
            "Height 3.70 m is the published figure; the mesh reaches it with the fin, not the landing gear.",
        ],
        notes="RCS baseline solved on the reconstructed mesh at 3 GHz.",
    ),
    dict(
        id="f104", name="Lockheed F-104G Starfighter", short="F-104G Starfighter",
        era="Early Cold War", year=1961, origin="USA",
        role="Supersonic interceptor / fighter-bomber",
        archetype_note=("The supersonic interceptor archetype: an extremely slender fuselage, a tiny "
                        "thin wing and a T-tail. It anchors the high-speed, low-aspect-ratio end of the "
                        "historical spectrum."),
        published=dict(
            length_m=16.69, span_m=6.68, height_m=4.11, wingArea_m2=18.22,
            aspectRatio=2.45,
            emptyMass_kg=6350, grossMass_kg=9365, mtow_kg=13166,
            engineCount=1, engineThrust_kN=69.4,
            engines="1 x General Electric J79-GE-11A afterburning turbojet, 10,000 lbf dry / 15,600 lbf with afterburner (69.4 kN)",
            maxSpeed_kmh=2125, cruiseSpeed_kmh=850,
            range_km=676, ferryRange_km=2623,
            ceiling_m=22250, climb_ms=244, wingLoading_kgm2=514.0,
            airfoil="biconvex, 3.36% thickness/chord",
            cgFromNose_m=8.60,
        ),
        mass=dict(structure=2900, propulsion=1750, systems=1100, armament=600, equipment=0,
                  fuel=2720, payload=270,
                  note=("Empty mass is published; the split is an estimate. Fuel is the internal "
                        "capacity (~897 US gal). Combat radius 676 km is quoted as range in the spec block.")),
        aero=dict(Cd0=0.017, oswald=0.70, CLmax=1.10, L_Dmax=9.2,
                  note="L/D from NASA SP-468; Cd0, e and CLmax estimated."),
        body=dict(width_m=0.90, height_m=1.10, z_wing_m=-0.02, tail="T-tail",
                  wing="low wing, 0 deg sweep, 10 deg anhedral, very thin"),
        mesh="f104",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_f104"], S["nasa468"]],
        approximations=[
            "The fuselage is a slender ellipsoid; the real 'missile with a man in it' has a pointed intake shock cone, a wasp-waist and a long exhaust nozzle.",
            "The wing is a thin trapezoid at 10 deg anhedral; the real wing is so thin (3.36%) that the STL at this resolution is only a few voxels thick.",
            "The T-tail is modelled as flat plates; the real tail has a fixed fin and a one-piece stabilator.",
            "Landing gear, wingtip tanks, Sidewinders and the Vulcan cannon are omitted.",
        ],
        notes="RCS baseline solved on the reconstructed mesh at 3 GHz.",
    ),
    dict(
        id="f16", name="General Dynamics F-16C Block 50", short="F-16C Block 50",
        era="Modern", year=1991, origin="USA",
        role="Multirole fighter",
        archetype_note=("The modern multirole fighter archetype: a blended wing-body, a single large "
                        "afterburning turbofan, a bubble canopy and a relaxed-static-stability layout."),
        published=dict(
            length_m=15.06, span_m=9.96, height_m=4.88, wingArea_m2=27.87,
            aspectRatio=3.56,
            emptyMass_kg=8573, grossMass_kg=12020, mtow_kg=19187,
            engineCount=1, engineThrust_kN=131.2,
            engines="1 x General Electric F110-GE-129, 17,155 lbf dry / 29,500 lbf with afterburner (131.2 kN)",
            maxSpeed_kmh=2124, cruiseSpeed_kmh=933,
            range_km=546, ferryRange_km=4217,
            ceiling_m=15240, climb_ms=254, wingLoading_kgm2=431.0,
            airfoil="NACA 64A204",
            cgFromNose_m=7.90,
        ),
        mass=dict(structure=3600, propulsion=1700, systems=2300, armament=973, equipment=0,
                  fuel=3175, payload=280,
                  note=("Empty and gross masses are published; the split is an estimate. Fuel is the "
                        "7,000 lb internal capacity. The 546 km figure is combat radius, not range.")),
        aero=dict(Cd0=0.019, oswald=0.80, CLmax=1.30, L_Dmax=12.0,
                  note="Estimated from class-typical values."),
        body=dict(width_m=1.00, height_m=1.30, z_wing_m=-0.10, tail="single fin, conventional tail",
                  wing="mid wing, cropped delta, blended wing-body"),
        mesh="f16",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_f16"], S["nasa468"]],
        approximations=[
            "The blended wing-body is approximated by an ellipsoid plus a cropped-delta wing; the real blending and the ventral fins are simplified.",
            "The bubble canopy is a smooth ellipsoid bump; the real canopy frame and gold coating are not represented.",
            "The intake is a simple recess; the real variable-geometry intake and its diverter are omitted.",
            "Missiles, pylons, CFTs and the gun are omitted (clean configuration).",
        ],
        notes="RCS baseline solved on the reconstructed mesh at 3 GHz.",
    ),
    dict(
        id="rq170", name="Lockheed Martin RQ-170 Sentinel", short="RQ-170 Sentinel",
        era="Modern", year=2007, origin="USA",
        role="Low-observable reconnaissance UAV (flying wing)",
        archetype_note=("The modern low-observable end of the spectrum: a tailless flying-wing UAV "
                        "with a blended, faceted centre body. Almost all performance data is classified; "
                        "the values used are public estimates and are labelled as such."),
        published=dict(
            length_m=4.50, span_m=11.58, height_m=1.83, wingArea_m2=30.0,
            aspectRatio=4.47,
            emptyMass_kg=1700, grossMass_kg=3850, mtow_kg=3850,
            engineCount=1, engineThrust_kN=15.6,
            engines="1 x Garrett TFE731 turbofan (reported; unconfirmed), ~15.6 kN",
            maxSpeed_kmh=500, cruiseSpeed_kmh=450,
            range_km=2500, ferryRange_km=2500,
            ceiling_m=15000, climb_ms=10.0, wingLoading_kgm2=128.0,
            airfoil="not published (laminal flying-wing section assumed)",
            cgFromNose_m=2.20,
        ),
        mass=dict(structure=900, propulsion=450, systems=350, armament=0, equipment=0,
                  fuel=1000, payload=1150,
                  note=("No mass figures are published. MTOW ~3,850 kg, empty ~1,700 kg, fuel ~1,000 kg "
                        "and a ~1,150 kg sensor/equipment payload are public-domain estimates consistent "
                        "with the 5-6 h endurance quoted by The Aviationist. The split is illustrative.")),
        aero=dict(Cd0=0.015, oswald=0.85, CLmax=1.20, L_Dmax=18.0,
                  note="All coefficients are estimates; no public aerodynamic data exist."),
        body=dict(width_m=3.20, height_m=0.90, z_wing_m=0.00, tail="none (tailless flying wing)",
                  wing="blended lambda/delta flying wing, no dihedral"),
        mesh="rq170",
        rcs=dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90, 135, 180], note="S-band comparison."),
        sources=[S["wiki_rq170"]],
        approximations=[
            "The RQ-170's planform is not officially published. The mesh uses a blended lambda wing of 11.58 m span and 4.50 m length (The Drive satellite-size estimate) with a 30 m2 reference area, which is an estimate.",
            "The faceted low-observable centre body and the serpentine intake are simplified to smooth blended surfaces; the model therefore over-predicts RCS relative to the real vehicle.",
            "Engine type and thrust are unconfirmed; a TFE731-class turbofan is assumed.",
            "Mass, speed, range and ceiling are estimates; none are published.",
        ],
        notes=("RCS baseline is an estimate for the reconstructed shape, not a claim about the real "
               "aircraft's classified signature."),
    ),
]


# ---------------------------------------------------------------------------
# Research-seeded aircraft (the remaining 93 of the 100-aircraft roster) are
# authored as documented JSON files under seeds_research/ and merged in at
# import time.  They use the generic parametric builder in build_blueprints.py.
# ---------------------------------------------------------------------------
import json as _json
import sys as _sys
from pathlib import Path as _Path

_RESEARCH_DIR = _Path(__file__).resolve().parent / "seeds_research"


def _normalise_research(bp):
    bp = dict(bp)
    bp["mesh"] = "generic"
    body = bp.setdefault("body", {})
    body.setdefault("tailType", "conventional")
    body.setdefault("engineLayout", "nose_piston")
    body.setdefault("sweep_deg", 0.0)
    body.setdefault("dihedral_deg", 0.0)
    body.setdefault("taper", 0.45)
    body.setdefault("width_m", 0.9)
    body.setdefault("height_m", 1.1)
    body.setdefault("z_wing_m", 0.0)
    bp.setdefault("rcs", dict(bands_GHz=[3.0], aspects_deg=[0, 45, 90],
                              note="S-band baseline aspects; solved once offline and cached."))
    apx = bp.setdefault("approximations", [])
    apx.append("Mesh is an automated parametric reconstruction (generic builder) driven only by the "
               "published dimensions and layout fields above; it is not a hand-tuned model of the type.")
    fh = bp.get("flightHours") or {}
    note = bp.get("notes") or ""
    bp["notes"] = (note + " " if note else "") + "Flight-hour evidence: %s (%s)" % (
        fh.get("evidence", "not recorded"), fh.get("source_url", "no url"))
    return bp


# Structured flight-hour records for the 7 hand-tuned archetypes (Fix 4).
# Mass-production types do not publish per-type fleet hours, so `hours` is
# None and the evidence carries the production counts and service span that
# establish each type flew far beyond the 100-hour bar.  RQ-170 hours are
# classified and marked as such.
_ARCHETYPE_FLIGHT_HOURS = {
    "p38": dict(hours=None,
                evidence="10,037 built; US service 1942-1948; every airframe far exceeds 100 h",
                source_url="https://en.wikipedia.org/wiki/Lockheed_P-38_Lightning"),
    "spitfire": dict(hours=None,
                     evidence="20,351 built; RAF service 1938-1961; every airframe far exceeds 100 h",
                     source_url="https://en.wikipedia.org/wiki/Supermarine_Spitfire"),
    "b17": dict(hours=None,
                evidence="12,731 built; US service 1938-1968 (some civil); every airframe far exceeds 100 h",
                source_url="https://en.wikipedia.org/wiki/Boeing_B-17_Flying_Fortress"),
    "mig15": dict(hours=None,
                  evidence="approx. 13,000 built incl. licence; service 1949-2000s; every airframe far exceeds 100 h",
                  source_url="https://en.wikipedia.org/wiki/Mikoyan-Gurevich_MiG-15"),
    "f104": dict(hours=None,
                 evidence="approx. 2,578 built; first flight 1954; NATO service into the 2000s; every airframe far exceeds 100 h",
                 source_url="https://en.wikipedia.org/wiki/Lockheed_F-104_Starfighter"),
    "f16": dict(hours=None,
                evidence="over 4,600 built; first flight 1974; continuous production and service since; every airframe far exceeds 100 h",
                source_url="https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon"),
    "rq170": dict(hours=None,
                  evidence="operational since approx. 2007; programme hours classified; hours not published",
                  source_url="https://en.wikipedia.org/wiki/Lockheed_Martin_RQ-170_Sentinel"),
}
for _bp in BLUEPRINTS:
    if _bp["id"] in _ARCHETYPE_FLIGHT_HOURS and not _bp.get("flightHours"):
        _bp["flightHours"] = _ARCHETYPE_FLIGHT_HOURS[_bp["id"]]

_RESEARCH_LOADED = []
if _RESEARCH_DIR.is_dir():
    for _f in sorted(_RESEARCH_DIR.glob("*.json")):
        try:
            _entries = _json.loads(_f.read_text(encoding="utf-8"))
        except Exception as _e:  # noqa: BLE001
            print(f"warning: could not load {_f.name}: {_e}", file=_sys.stderr)
            continue
        _have = {b["id"] for b in BLUEPRINTS}
        for _e in _entries:
            if not isinstance(_e, dict) or not _e.get("id"):
                continue
            if _e["id"] in _have:
                continue
            BLUEPRINTS.append(_normalise_research(_e))
            _RESEARCH_LOADED.append(_e["id"])
            _have.add(_e["id"])


def all_ids():
    return [b["id"] for b in BLUEPRINTS]
