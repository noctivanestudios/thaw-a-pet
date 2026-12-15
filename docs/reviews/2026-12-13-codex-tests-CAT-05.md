# CAT-05 | Independent test review, December 13

Independent Astra reviewed the timing change and the simulation at source level. Numerical sweep maximum horizontal velocity was 45.86 studs/s and within walk + 8. Review did not include a live chase. [Measurements and remaining failures](../qa/dec12-184/thaw/r212/README.md).

## P2 | Reach measured from feet

At 8 studs directly overhead, the server can reach the runner. Both simulations rejected it because their owner stood at Y=0. The game checks the grounded character root at Y=3 with a vertical tolerance of 6. A flyer also has a visual lift of 1.1 studs. Treating the drawn model as the real runner would introduce a second error near the ceiling.

2594acc6 uses STAND for reach and keeps floor coordinates for route finding. LagModel sends visual lift with the pose and records the unlifted server trail. The flight act suppresses flutter. The model omits the small cosmetic idle oscillation on level ground. In 15910d93 a settled chase keeps XZ inside the ring for two identical paths. At a 7.2 stud peak both are covered throughout. At 8.6 the lifted crest leaves the ring on screen while the authoritative trail stays in reach. Eight CatchLag tests passed offline and in detached Studio.

## P3 | Timing tests could pass if the runner ignored its glide

2594acc6 steps an actual runner through the tell and samples its climb around 40% of air time. This checks the action carries the delay into movement. The speed bound, derivative at the ramps and unchanged descent also have direct test coverage. Detached Studio passed 41 Flight cases at this revision, skipping only the offline source scan.

## Second review | Pose elapsed time and lag reporting

Astra confirmed the first two corrections and the client state names. P2 in the Kilncoil test reset the flight clock at the start of the level and descending sections. That kept the head up at 36 degrees instead of letting it settle to about 8.9 degrees at the end of the level section. 71099ade preserves the elapsed frame count until the state changes and checks that angle is between zero and 12 degrees at all three rates.

P3 in LagModel searched the base trajectory using a pose lifted by 1.1 studs. This biased draw delay estimates on slopes. 71099ade subtracts that offset before the nearest-time search. This diagnostic never controls coverage, reach, cuts or actual flight. The updated Flight and CatchLag tests passed in Lune.

## Outstanding acceptance

The two review findings above are addressed. Several species still fly too rarely. Path repetition, real-map route queries, phone play and concurrent runner timings require further evidence. Passing a deterministic ridge replay cannot close CAT-05.
