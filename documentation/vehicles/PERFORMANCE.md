# Vehicle performance rankings

The 1994 Toyota Supra MK IV (#069) leads all four rated categories. The 1987 Supra Turbo (#085) has separate tuning. The BMW M3 GTR E46 (#189) ranks second overall at 94. The BMW M3 GT2 (#097) is a different model. The two BMW 320i STW liveries share the same performance.

These are fictional game-balance targets. A driving simulation has yet to apply or measure them. Sprint time covers 0–100 km/h. Stopping distance covers 100–0 km/h. Handling measures cornering on a 100-point scale.

Each [vehicle definition](../../resources/vehicles) has an editable Stats resource. [VehicleStats](../../scripts/vehicles/vehicle_stats.gd) scores the following categories equally, clamps each score to 0–100 and rounds the average. Power, torque, weight, drivetrain and gears describe the build without double-counting their effects.

| Category | Zero points | Full points |
|---|---:|---:|
| Top speed | 100 km/h | 500 km/h |
| Sprint | 10 s | 1.5 s |
| Stopping distance | 50 m | 18 m |
| Handling | 0 | 100 |

Press **S** in the showroom to hide or restore the overlay. Run `godot --headless --script tests/vehicle_stats.gd` to validate and print the rows below from the catalog.

![Supra showroom stats](supra-stats.jpg)

| ID | Car | Rating | Drive | Gears | hp | Nm | kg | km/h | Sprint (s) | Stop (m) | Handling |
|---|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 069 | Toyota Supra MK IV (1994) | 100 | RWD | 6 | 2500 | 2600 | 1250 | 500 | 1.5 | 18.0 | 100 |
| 189 | BMW M3 GTR E46 (2005) | 94 | RWD | 6 | 1650 | 1550 | 1120 | 448 | 1.9 | 20.0 | 99 |
| 159 | Formula 1 Genérico 2 | 89 | RWD | 8 | 1050 | 810 | 798 | 371 | 2.1 | 19.0 | 99 |
| 027 | Kralzfiller Oxeontrocollecto XSR Oprettòrium | 86 | AWD | 7 | 1040 | 910 | 1090 | 386 | 2.2 | 23.0 | 96 |
| 128 | Bugatti Tourbillon 2024 | 85 | AWD | 8 | 1840 | 1820 | 1960 | 455 | 2.0 | 28.0 | 88 |
| 140 | 2024 Ferrari 499P | 84 | AWD | 7 | 715 | 735 | 1040 | 352 | 2.5 | 22.0 | 97 |
| 005 | Tokii Abyss GT.7 V12 | 83 | AWD | 8 | 1220 | 1120 | 1490 | 407 | 2.3 | 27.0 | 91 |
| 126 | Koenigsegg One:1 | 83 | RWD | 7 | 1385 | 1390 | 1360 | 439 | 2.5 | 28.0 | 89 |
| 132 | Pagani Huayra R | 83 | RWD | 6 | 870 | 770 | 1060 | 374 | 2.6 | 24.0 | 96 |
| 127 | Koenigsegg Gemera LB⭐silhouette | 82 | AWD | 9 | 1980 | 2200 | 1840 | 419 | 1.9 | 29.0 | 86 |
| 142 | Alpine A480 Le Mans Hypercar | 82 | RWD | 6 | 710 | 725 | 955 | 344 | 2.6 | 23.0 | 96 |
| 124 | Koenigsegg Agera RS | 81 | RWD | 7 | 1410 | 1420 | 1395 | 451 | 2.6 | 30.0 | 85 |
| 134 | Mclaren W1 | 81 | RWD | 8 | 1290 | 1370 | 1410 | 368 | 2.5 | 26.0 | 93 |
| 112 | McLaren Senna Free | 80 | RWD | 7 | 820 | 834 | 1280 | 342 | 2.7 | 25.0 | 95 |
| 131 | Mercedes AMG One | 80 | AWD | 7 | 1090 | 1100 | 1680 | 355 | 2.6 | 26.0 | 94 |
| 143 | Le Mans Prototype | 80 | RWD | 6 | 645 | 631 | 920 | 333 | 2.8 | 24.0 | 94 |
| 089 | BMW M4 DTM | 79 | RWD | 6 | 615 | 665 | 1060 | 321 | 2.9 | 24.0 | 95 |
| 123 | Bugatti Divo | 79 | AWD | 7 | 1550 | 1650 | 1910 | 389 | 2.3 | 29.0 | 89 |
| 135 | 2023 \| Aston Martin valhalla concept | 79 | AWD | 8 | 1095 | 1140 | 1580 | 358 | 2.4 | 27.0 | 91 |
| 136 | 2010 \| Porsche 918 Spyder Concept Study updated | 78 | AWD | 7 | 915 | 1290 | 1640 | 353 | 2.5 | 28.0 | 90 |
| 092 | 2024 Porsche 992 GT3 R | 77 | RWD | 6 | 570 | 508 | 1250 | 306 | 3.0 | 25.0 | 95 |
| 095 | 2020 McLaren 720S GT3 | 77 | RWD | 6 | 605 | 682 | 1245 | 315 | 3.0 | 25.0 | 94 |
| 094 | Toyota GR GT3 | 76 | RWD | 6 | 610 | 678 | 1295 | 313 | 3.1 | 26.0 | 93 |
| 114 | Porsche 911 GT2 RS With Angle Eyes | 76 | RWD | 7 | 730 | 770 | 1440 | 346 | 2.8 | 28.0 | 89 |
| 133 | 2022 \| Pagani Utopia | 76 | RWD | 7 | 885 | 1120 | 1340 | 369 | 2.9 | 29.0 | 87 |
| 087 | BMW M4 GT3 | 75 | RWD | 6 | 590 | 693 | 1280 | 302 | 3.2 | 26.0 | 93 |
| 105 | Ferrari 488 Pista | 75 | RWD | 7 | 735 | 788 | 1360 | 345 | 2.8 | 29.0 | 88 |
| 120 | Pagani Huayra | 75 | RWD | 7 | 765 | 1030 | 1390 | 378 | 3.1 | 30.0 | 85 |
| 125 | Bugatti Veyron | 75 | AWD | 7 | 1100 | 1330 | 1875 | 414 | 2.5 | 32.0 | 76 |
| 091 | 1989 Audi 90 quattro IMSA GTO | 74 | AWD | 6 | 735 | 720 | 1210 | 316 | 2.8 | 28.0 | 89 |
| 093 | McLaren GT3 | 74 | RWD | 6 | 565 | 623 | 1270 | 308 | 3.1 | 27.0 | 92 |
| 088 | 1999 Dodge Viper GTS-R ORECA | 73 | RWD | 6 | 720 | 830 | 1240 | 337 | 3.3 | 28.0 | 87 |
| 071 | Nissan Skyline R34 GT-R | 72 | AWD | 6 | 685 | 760 | 1490 | 338 | 3.0 | 31.0 | 85 |
| 097 | 2011 BMW M3 GT2 (Le Mans) | 72 | RWD | 6 | 530 | 535 | 1230 | 298 | 3.5 | 27.0 | 91 |
| 109 | Dodge Viper ACR Extreme Aero | 71 | RWD | 6 | 675 | 835 | 1500 | 293 | 3.4 | 28.0 | 90 |
| 111 | McLaren Spider | 71 | RWD | 7 | 705 | 751 | 1460 | 335 | 3.0 | 31.0 | 84 |
| 115 | Porsche 718 Boxster Spyder RS | 70 | RWD | 7 | 510 | 466 | 1405 | 313 | 3.4 | 30.0 | 87 |
| 188 | Dodge Viper SRT | 69 | RWD | 6 | 655 | 820 | 1530 | 334 | 3.4 | 31.0 | 81 |
| 102 | 2004 Cadillac CTS-V race car | 67 | RWD | 6 | 565 | 670 | 1350 | 301 | 3.8 | 30.0 | 82 |
| 110 | Lamborghini Gallardo 2010 | 66 | AWD | 6 | 570 | 550 | 1480 | 327 | 3.5 | 33.0 | 79 |
| 179 | Dodge Viper 2010 | 66 | RWD | 6 | 620 | 770 | 1540 | 327 | 3.6 | 33.0 | 77 |
| 183 | Ford Mustang Shelby GT500 | 66 | RWD | 7 | 795 | 886 | 1850 | 321 | 3.5 | 32.0 | 76 |
| 081 | Nissan Skyline GTR r33 | 65 | AWD | 5 | 512 | 585 | 1505 | 304 | 3.7 | 33.0 | 80 |
| 098 | BMW M3 E30 DTM | 65 | RWD | 6 | 365 | 337 | 985 | 278 | 4.3 | 30.0 | 86 |
| 106 | Ferrari f40 | 65 | RWD | 5 | 540 | 610 | 1195 | 332 | 3.7 | 34.0 | 78 |
| 113 | 2010 Mercedes SLS AMG | 65 | RWD | 7 | 590 | 672 | 1620 | 320 | 3.6 | 33.0 | 76 |
| 062 | LOTUS ÉLISE | 64 | RWD | 6 | 245 | 255 | 865 | 252 | 4.1 | 31.0 | 88 |
| 108 | Chevrolet Corvette C7 Stingray | 63 | RWD | 7 | 495 | 641 | 1515 | 303 | 3.9 | 33.0 | 75 |
| 099 | 1996 BMW 320i STW Fina | 61 | RWD | 6 | 312 | 271 | 1010 | 265 | 4.8 | 31.0 | 84 |
| 101 | 2011 Volvo C30 WTCC | 61 | FWD | 6 | 335 | 425 | 1135 | 263 | 4.7 | 31.0 | 83 |
| 103 | 1996 BMW 320i STW Custom Livery | 61 | RWD | 6 | 312 | 271 | 1010 | 265 | 4.8 | 31.0 | 84 |
| 076 | BMW M3 e92 [stance] | 59 | RWD | 7 | 465 | 455 | 1555 | 291 | 4.2 | 34.0 | 72 |
| 100 | 1970 BMW 3.0 CSL | 59 | RWD | 5 | 378 | 411 | 1110 | 281 | 4.6 | 34.0 | 77 |
| 012 | Muscle Car Concept | 58 | RWD | 6 | 625 | 780 | 1670 | 305 | 3.8 | 36.0 | 63 |
| 141 | Ford GT40 MkII | 58 | RWD | 4 | 535 | 670 | 1230 | 327 | 4.0 | 37.0 | 65 |
| 181 | Ford Mustang Shelby 2012 | 58 | RWD | 6 | 570 | 711 | 1710 | 302 | 4.0 | 36.0 | 66 |
| 072 | Mazda RX-7 FC | 57 | RWD | 5 | 345 | 373 | 1215 | 267 | 4.9 | 34.0 | 78 |
| 013 | Generic Sport Coupé Car | 56 | RWD | 6 | 372 | 445 | 1350 | 270 | 4.6 | 35.0 | 73 |
| 085 | 1987 Toyota Supra Turbo | 55 | RWD | 5 | 390 | 482 | 1495 | 278 | 4.8 | 36.0 | 70 |
| 075 | BMW M3 E30 | 53 | RWD | 5 | 265 | 290 | 1145 | 249 | 5.6 | 35.0 | 76 |
| 186 | dodge challenger srt8 | 53 | RWD | 6 | 498 | 650 | 1885 | 286 | 4.5 | 37.0 | 61 |
| 122 | Porsche 911 (930) Turbo 1975 | 50 | RWD | 4 | 328 | 432 | 1200 | 272 | 5.1 | 38.0 | 62 |
| 004 | Ironvale GT 1969 - Muscle Coupe (Game-Ready) | 48 | RWD | 5 | 475 | 630 | 1550 | 274 | 4.7 | 40.0 | 54 |
| 184 | Ford Mustang Mach 1 | 48 | RWD | 5 | 451 | 592 | 1560 | 262 | 5.0 | 39.0 | 58 |
| 003 | Elegant 60s Sportscar | 47 | RWD | 5 | 315 | 390 | 1210 | 259 | 5.5 | 39.0 | 61 |
| 066 | Datsun 280Z | 46 | RWD | 5 | 265 | 322 | 1190 | 241 | 5.8 | 39.0 | 64 |
| 079 | 1984 Mercedes 190E | 46 | RWD | 5 | 240 | 278 | 1290 | 235 | 6.4 | 37.0 | 69 |
| 175 | Classic Shelby Mustang | 43 | RWD | 4 | 420 | 546 | 1480 | 251 | 5.3 | 41.0 | 51 |
| 185 | 1967 Ford Mustang Fastback - 4096px² | 40 | RWD | 4 | 355 | 485 | 1370 | 239 | 5.9 | 42.0 | 53 |
| 058 | 1976 Volkswagen Golf GTI Mk1 | 37 | FWD | 5 | 138 | 176 | 825 | 202 | 7.6 | 41.0 | 67 |
| 180 | 1965 Ford Mustang | 35 | RWD | 4 | 285 | 395 | 1300 | 223 | 6.5 | 43.0 | 48 |
| 190 | Daewoo Lanos 1.3 | 21 | FWD | 5 | 82 | 115 | 1050 | 168 | 13.5 | 44.0 | 49 |
