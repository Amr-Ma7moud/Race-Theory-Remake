# Three additional circuits

Each scene is a self-contained loop. In the editor open the desired scene and press F6. The roads share materials and a common scale with Porto Alto. All challenges come from the geometry and sightlines. There is no scripted difficulty, wind, vehicle physics or track selector.

![All four centreline profiles at the same scale](circuits.png)

## Saltwind

A 14 m wide speedway on a dry basin. The two ends have different radii. A broad banked approach leads into a tighter return, so the entry speed that works at one end may be too high at the other. Peak cross slope from banking reaches 16% before road crown. The stand, light poles and static turbines give reference points on the long straights.

[Driver](screenshots/SaltwindDriver.jpg) · [Banked bend](screenshots/SaltwindFeature.jpg) · [Overview](screenshots/SaltwindOverview.jpg)

## Red Gorge

An 11 m wide climb through red sandstone switchbacks rises nearly 159 m from the lowest to the highest point. The descent tests braking downhill, with a peak absolute grade of 12.75%. Seven approaches have 150, 100 and 50 m boards measured approximately along the centreline to the local curvature peak. They are fixed distance references. Braking points depend on a future vehicle model.

[Driver](screenshots/RedGorgeDriver.jpg) · [Switchback approach](screenshots/RedGorgeFeature.jpg) · [Overview](screenshots/RedGorgeOverview.jpg)

## Fern Run

A 10 m wide forest circuit with 14 changes of bend direction. The centreline spends only about 135 m in total at radii greater than 2 km. Exiting one turn wide can compromise the next entry. Cut banks, tree cover and rolling hills limit forward visibility.

[Driver](screenshots/FernRunDriver.jpg) · [Linked bends](screenshots/FernRunFeature.jpg) · [Overview](screenshots/FernRunOverview.jpg)

## Geometry checks

|Track|Length|Minimum plan radius|Road stations|Collision triangles|
|---|---:|---:|---:|---:|
|Saltwind|4,032.67 m|173 m|2,016|16,128|
|Red Gorge|4,996.83 m|25 m|2,499|19,992|
|Fern Run|3,547.60 m|39 m|1,851|14,808|

Measurements use exported vertices. Radius estimates use the horizontal angle change between adjacent centreline segments. Bend direction counts exclude near-straight samples below 0.001 radians per metre. Every asphalt and shoulder quad matched the corresponding static collision vertices. The checks covered longitudinal and lateral seams, the wraparound join and nonzero triangle areas. The collision surface extends 1.8 m beyond each asphalt edge. Barriers and scenery are visual only.

These are environment previews. No driving tests, full-lap clearance certification or frame-rate measurements have been performed on the additional circuits. Distant terrain and rock silhouettes remain simplified. The Porto Alto performance samples apply only to Porto Alto.
