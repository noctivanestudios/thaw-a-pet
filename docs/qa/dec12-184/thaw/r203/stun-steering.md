# Stun steering | f40f1978

Run `lune run tools/sim/catch_sim.luau --twist stun --runs 30`. Exit 1. Each row uses the same thirty seeds with and without the stun. The catch counts show both runs. The first thirty Beluga seeds are also included in the sixty-seed diagnostic. Gains are in studs. Fill measures time in range times ring fill rate.

| Stun species | Chaser | Caught on/off | Hit/strikes | Gain | Median on/off s | Fill |
|---|---|---|---|---|---|---|
| inky_octopus | lead | 30/30 | 59/59 | 13.9 | 16.2 / 14.3 | 1.00 |
| inky_octopus | direct | 30/30 | 60/60 | 14.2 | 16.2 / 14.3 | 1.00 |
| inky_octopus | behind 3 | 30/30 | 85/86 | 11.3 | 29.8 / 27.8 | 1.00 |
| inky_octopus | phone ping | 30/30 | 60/60 | 14.2 | 16.1 / 14.2 | 1.00 |
| inky_octopus | dodge | 30/30 | 0/58 | - | 14.3 / 14.3 | 1.00 |
| inky_octopus | dodge phone | 30/30 | 0/59 | - | 14.2 / 14.2 | 1.00 |
| howl_wolf | lead | 30/30 | 60/60 | 13.9 | 19.8 / 18.0 | 1.01 |
| howl_wolf | direct | 30/30 | 60/60 | 13.9 | 19.8 / 18.0 | 1.01 |
| howl_wolf | behind 3 | 30/30 | 82/82 | 12.4 | 36.7 / 34.3 | 1.00 |
| howl_wolf | phone ping | 30/30 | 66/66 | 15.1 | 19.8 / 17.8 | 1.01 |
| howl_wolf | dodge | 30/30 | 0/63 | - | 18.0 / 18.0 | 1.01 |
| howl_wolf | dodge phone | 30/30 | 0/80 | - | 17.8 / 17.8 | 1.01 |
| bellows_beetle | lead | 30/30 | 79/80 | 14.7 | 20.8 / 18.3 | 1.00 |
| bellows_beetle | direct | 30/30 | 75/76 | 14.7 | 20.4 / 18.3 | 1.00 |
| bellows_beetle | behind 3 | 30/30 | 73/77 | 14.7 | 36.7 / 34.6 | 1.00 |
| bellows_beetle | phone ping | 30/30 | 80/80 | 14.5 | 20.7 / 18.3 | 1.00 |
| bellows_beetle | dodge | 30/30 | 0/74 | - | 18.3 / 18.3 | 1.00 |
| bellows_beetle | dodge phone | 30/30 | 0/68 | - | 18.3 / 18.3 | 1.00 |
| kiln_tortoise | lead | 30/30 | 90/90 | 11.1 | 31.4 / 28.9 | 1.00 |
| kiln_tortoise | direct | 30/30 | 90/90 | 11.1 | 31.4 / 28.9 | 1.00 |
| kiln_tortoise | behind 3 | 30/30 | 30/30 | 11.1 | 55.7 / 54.9 | 1.00 |
| kiln_tortoise | phone ping | 30/30 | 90/90 | 11.1 | 31.4 / 29.0 | 1.00 |
| kiln_tortoise | dodge | 30/30 | 0/90 | - | 28.9 / 28.9 | 1.00 |
| kiln_tortoise | dodge phone | 30/30 | 0/90 | - | 28.9 / 29.0 | 1.00 |
| fungus_tortoise | lead | 30/30 | 88/90 | 11.7 | 34.5 / 32.0 | 1.00 |
| fungus_tortoise | direct | 30/30 | 90/90 | 11.7 | 34.5 / 32.0 | 1.00 |
| fungus_tortoise | behind 3 | 30/30 | 30/30 | 11.7 | 61.0 / 60.2 | 1.00 |
| fungus_tortoise | phone ping | 30/30 | 90/90 | 11.7 | 34.5 / 32.0 | 1.00 |
| fungus_tortoise | dodge | 30/30 | 0/90 | - | 32.0 / 32.0 | 1.00 |
| fungus_tortoise | dodge phone | 30/30 | 0/93 | - | 32.0 / 32.0 | 1.00 |
| glimmeye | lead | 30/30 | 88/90 | 15.5 | 27.2 / 24.7 | 1.00 |
| glimmeye | direct | 30/30 | 90/93 | 15.5 | 27.2 / 24.7 | 1.00 |
| glimmeye | behind 3 | 30/30 | 31/31 | 15.5 | 47.1 / 46.3 | 1.00 |
| glimmeye | phone ping | 30/30 | 87/90 | 15.3 | 27.2 / 24.7 | 1.00 |
| glimmeye | dodge | 30/30 | 0/95 | - | 24.7 / 24.7 | 1.00 |
| glimmeye | dodge phone | 30/30 | 0/94 | - | 24.7 / 24.7 | 1.00 |
| beluga | lead | 30/30 | 84/86 | 14.9 | 47.9 / 48.5 | 1.00 |
| beluga | direct | 30/30 | 80/83 | 14.9 | 53.8 / 43.8 | 1.15 |
| beluga | behind 3 | 30/30 | 33/35 | 14.9 | 82.6 / 81.9 | 1.00 |
| beluga | phone ping | 30/30 | 81/83 | 14.9 | 61.0 / 51.3 | 1.22 |
| beluga | dodge | 30/30 | 0/86 | - | 54.8 / 48.5 | 1.16 |
| beluga | dodge phone | 30/30 | 1/89 | 14.1 | 46.9 / 51.3 | 1.04 |
| radiant_sentinel | lead | 30/30 | 86/90 | 15.7 | 42.2 / 39.7 | 1.00 |
| radiant_sentinel | direct | 30/30 | 88/90 | 15.7 | 42.2 / 39.7 | 1.00 |
| radiant_sentinel | behind 3 | 30/30 | 25/26 | 15.7 | 74.7 / 73.9 | 1.00 |
| radiant_sentinel | phone ping | 30/30 | 88/90 | 15.7 | 42.3 / 39.8 | 1.00 |
| radiant_sentinel | dodge | 30/30 | 0/90 | - | 39.7 / 39.7 | 1.00 |
| radiant_sentinel | dodge phone | 30/30 | 1/116 | 14.0 | 39.8 / 39.8 | 1.00 |

## Open checks

- dodge beluga: catch fairness
- stun paths behind 3 zone 8: 1.31 loops/min, 96.7% looped, 0.43/0.67 orbits/min, 0.7% edge, 0 stuck/inside
- stun paths behind 3 zone 4: 2.46 loops/min, 86.7% looped, 1.09/1.26 orbits/min, 2.9% edge, 0 stuck/inside
- stun paths direct zone 7: 2.05 loops/min, 96.7% looped, 0.42/1.08 orbits/min, 2.2% edge, 0 stuck/inside
- stun paths dodge zone 5: 4.66 loops/min, 91.7% looped, 1.23/0.80 orbits/min, 2.5% edge, 0 stuck/inside
- stun paths dodge zone 8: 2.67 loops/min, 100.0% looped, 0.71/1.16 orbits/min, 1.8% edge, 0 stuck/inside
- stun paths direct zone 5: 4.51 loops/min, 91.7% looped, 1.62/1.16 orbits/min, 2.6% edge, 0 stuck/inside
- stun paths phone ping zone 6: 4.70 loops/min, 96.7% looped, 2.85/2.85 orbits/min, 3.6% edge, 0 stuck/inside
- stun paths lead zone 7: 2.23 loops/min, 93.3% looped, 0.33/1.23 orbits/min, 1.6% edge, 0 stuck/inside
- stun paths dodge phone zone 7: 2.10 loops/min, 100.0% looped, 0.30/1.25 orbits/min, 1.3% edge, 0 stuck/inside
- stun paths dodge zone 6: 5.36 loops/min, 98.3% looped, 2.12/2.08 orbits/min, 3.6% edge, 0 stuck/inside
- stun paths direct zone 4: 4.76 loops/min, 96.7% looped, 2.43/1.62 orbits/min, 1.4% edge, 0 stuck/inside
- stun paths dodge phone zone 4: 5.39 loops/min, 93.3% looped, 0.45/0.79 orbits/min, 0.5% edge, 0 stuck/inside
- stun paths lead zone 3: 1.72 loops/min, 43.3% looped, 0.25/0.00 orbits/min, 0.2% edge, 0 stuck/inside
- stun paths behind 3 zone 3: 3.08 loops/min, 93.3% looped, 0.27/0.20 orbits/min, 0.1% edge, 0 stuck/inside
- stun paths direct zone 6: 5.08 loops/min, 100.0% looped, 2.20/1.98 orbits/min, 4.6% edge, 0 stuck/inside
- stun paths behind 3 zone 7: 1.39 loops/min, 93.3% looped, 0.35/0.53 orbits/min, 1.1% edge, 0 stuck/inside
- stun paths lead zone 6: 4.96 loops/min, 100.0% looped, 2.14/1.46 orbits/min, 4.7% edge, 0 stuck/inside
- stun paths direct zone 3: 1.84 loops/min, 50.0% looped, 0.00/0.12 orbits/min, 0.5% edge, 0 stuck/inside
- stun paths dodge phone zone 6: 5.50 loops/min, 100.0% looped, 1.73/2.29 orbits/min, 3.2% edge, 0 stuck/inside
- stun paths dodge phone zone 3: 1.97 loops/min, 46.7% looped, 0.00/0.56 orbits/min, 0.6% edge, 0 stuck/inside
- stun paths lead zone 5: 4.11 loops/min, 93.3% looped, 1.35/0.54 orbits/min, 3.0% edge, 0 stuck/inside
- stun paths phone ping zone 4: 4.03 loops/min, 86.7% looped, 1.71/1.61 orbits/min, 1.4% edge, 0 stuck/inside
- stun paths dodge phone zone 5: 3.86 loops/min, 83.3% looped, 1.02/2.33 orbits/min, 3.0% edge, 0 stuck/inside
- stun paths phone ping zone 5: 3.84 loops/min, 86.7% looped, 1.73/1.27 orbits/min, 1.9% edge, 0 stuck/inside
- stun paths dodge phone zone 8: 2.66 loops/min, 100.0% looped, 0.45/0.96 orbits/min, 1.3% edge, 0 stuck/inside
- stun paths direct zone 8: 3.18 loops/min, 100.0% looped, 0.62/1.52 orbits/min, 1.1% edge, 0 stuck/inside
- stun paths lead zone 4: 3.65 loops/min, 86.7% looped, 2.23/1.12 orbits/min, 1.4% edge, 0 stuck/inside
- stun paths phone ping zone 8: 2.46 loops/min, 90.0% looped, 0.66/1.33 orbits/min, 1.5% edge, 0 stuck/inside
- stun paths lead zone 8: 2.61 loops/min, 100.0% looped, 0.24/1.47 orbits/min, 2.2% edge, 0 stuck/inside
- stun paths behind 3 zone 5: 1.90 loops/min, 71.7% looped, 0.43/0.39 orbits/min, 6.2% edge, 0 stuck/inside
- stun paths dodge zone 7: 2.34 loops/min, 100.0% looped, 0.55/1.17 orbits/min, 1.7% edge, 0 stuck/inside
- stun paths phone ping zone 7: 1.73 loops/min, 96.7% looped, 0.48/1.34 orbits/min, 2.3% edge, 0 stuck/inside
- stun paths behind 3 zone 6: 1.68 loops/min, 81.7% looped, 0.48/0.37 orbits/min, 6.7% edge, 0 stuck/inside
- stun paths dodge zone 4: 4.67 loops/min, 100.0% looped, 1.22/1.89 orbits/min, 0.8% edge, 0 stuck/inside
