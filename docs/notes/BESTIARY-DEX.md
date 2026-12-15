# Bestiary dex entries (spec rev 42)

Owner request, 2026-12-04: "In the Bestiary you didn't write a short description for each pet, like in a
Pokedex. It needs doing." Each found species shows this entry under its title, chips and swatches, before
the research lines, with no research needed. Source: `DEX` in `src/shared/Config/Pets.luau` (this file is
generated from it for review; edit the config, not this list).

Rules (checked in `tests/Album.spec.luau`): one or two short sentences, at most 120 characters, ending
with . ! or ?, printable ASCII only, every entry unique, never the species' `feature` line (research
level 1 still reveals that), never the name of another species. Written about how the animal lives and
moves in its zone (its chase archetype: runner, jumper, heavy, trickster, flyer, phantom), sometimes the
ice and the thaw. Original text, no brands or franchise references.

| # | Name | Zone | Rarity | Archetype | Entry |
|---|------|------|--------|-----------|-------|
| 001 | Birchling Fawn | Birch Backwater | common | runner | Practises its first big runs along the riverbank, then flops in the clover to rest its knobbly knees. |
| 002 | Mossbun | Birch Backwater | common | jumper | Hops in neat little circles to flatten a bed of moss, then naps there until the dew wakes it up. |
| 003 | Reedling | Birch Backwater | common | runner | Waddles off in a hurry whenever it is spotted, quacking orders at nobody in particular. |
| 004 | Puddlehop | Birch Backwater | common | jumper | Never walks if it can hop. It tests every puddle with one big splash before it moves in. |
| 005 | Acorn Squeak | Birch Backwater | common | jumper | Buries acorns all over the backwater and forgets most of them, so little birches sprout wherever it goes. |
| 006 | Barkquill | Birch Backwater | uncommon | runner | Snuffles for beetles under the leaves at dusk and trots off grumbling if anyone interrupts supper. |
| 007 | Lilynewt | Birch Backwater | uncommon | runner | Zips through the shallows in quick wiggles and naps wherever the water is warmest. |
| 008 | Fernfox | Birch Backwater | uncommon | runner | Pounces on dragonflies, misses, and pretends it meant to. Very fast once it decides to leave. |
| 009 | Pebbleback | Birch Backwater | uncommon | heavy | Slow, stubborn and happy. It takes a whole afternoon to cross the stream and enjoys every step. |
| 010 | Ripple Otter | Birch Backwater | rare | runner | Slides down muddy banks on its belly, again and again, squeaking louder every time. |
| 011 | Hootlet | Birch Backwater | rare | flyer | Practises flying in short, wobbly loops and lands a little crooked, then hoots as if it was perfect. |
| 012 | Dambuilder Beaver | Birch Backwater | rare | jumper | Patches the dam every morning, even where nothing leaks, and slaps its tail to call the others to work. |
| 013 | Silverbirch Stag | Birch Backwater | epic | runner | Clears the birch fences in one bound and stops to listen at every snapping twig before it runs on. |
| 014 | Mosscoat Badger | Birch Backwater | epic | runner | Digs cosy burrows under the bank and rearranges its bed of leaves at least ten times a day. |
| 015 | Elderbark Bear | Birch Backwater | legendary | jumper | Slept through a hundred winters in the ice. Now it hums while it wanders the grove, happy to be warm. |
| 016 | Dusty Mole | Amber Quarry | common | runner | Tunnels so fast the ground ripples behind it, then surfaces blinking, a little surprised by daylight. |
| 017 | Wiggle Grub | Amber Quarry | common | trickster | Wriggles left, wriggles right and somehow ends up behind you. Nobody knows how it does that. |
| 018 | Lookout Meerkat | Amber Quarry | common | jumper | Takes turns on guard duty with its friends and gives a sharp chirp whenever a heat beam glows nearby. |
| 019 | Cheeky Gopher | Amber Quarry | common | jumper | Keeps a secret pantry under every terrace and hops between them all day, checking that nothing is missing. |
| 020 | Rollshell Armadillo | Amber Quarry | uncommon | runner | Trundles along the quarry rails like a tiny train and gives a little huff at every corner. |
| 021 | Quarry Shrew | Amber Quarry | uncommon | runner | Always busy, always hungry. Its tiny feet patter so fast it sounds like rain on the stones. |
| 022 | Amber Beetle | Amber Quarry | uncommon | trickster | Zigzags across the warm rock and hides in cracks that glow the same colour as its back. |
| 023 | Tunnel Ferret | Amber Quarry | uncommon | runner | Dives into one tunnel and shoots out of another, then bounces about in delight at your puzzled face. |
| 024 | Scaleroll Pangolin | Amber Quarry | rare | runner | Walks on its back legs with its tail for balance and sniffs out ant trails along the terraces. |
| 025 | Minecart Rat | Amber Quarry | rare | runner | Knows every track in the quarry by heart and races the old carts down the steepest slope just for fun. |
| 026 | Geode Tortoise | Amber Quarry | rare | heavy | Hums deep notes that make the crystals ring. It has been crossing the same terrace since last spring. |
| 027 | Longsnout Aardvark | Amber Quarry | epic | runner | Sleeps all day in a cool burrow and slurps up ants at night with one long, sticky tongue. |
| 028 | Sunpatch Lynx | Amber Quarry | epic | runner | Follows the sunlight around the quarry from rock to rock and pounces on its own shadow. |
| 029 | Drillhorn Rhino | Amber Quarry | legendary | runner | Charges in straight lines and turns only when it must. Its footsteps shake pebbles off the cliffs. |
| 030 | Amberheart Wyrm | Amber Quarry | mythic | trickster | Coils and uncoils through the deepest tunnels. Old miners said its warmth kept the ice away. |
| 031 | Stripefin | Coral Tide | common | trickster | Darts in and out of the anemones so quickly that it seems to be in two places at once. |
| 032 | Pinch Crab | Coral Tide | common | runner | Scuttles sideways at full speed and waves both claws to look much bigger than it really is. |
| 033 | Tidestar | Coral Tide | common | jumper | Cartwheels across the wet sand when the tide goes out and sticks to the first cool rock it finds. |
| 034 | Puff Blowfish | Coral Tide | common | jumper | Bounces along the shore in springy hops and blows bubbles at anything it finds interesting. |
| 035 | Shell Hermit | Coral Tide | uncommon | runner | Tries on every empty shell it meets and admires itself in the tide pools before choosing one. |
| 036 | Tide Seal | Coral Tide | uncommon | heavy | Flops along the reef with happy barks and claps its flippers whenever a wave splashes its face. |
| 037 | Bubble Jelly | Coral Tide | uncommon | phantom | Turns see-through and drifts out of sight, then reappears a little further off as if nothing happened. |
| 038 | Coral Seahorse | Coral Tide | rare | trickster | Bobs upright through the water and turns its head both ways before every careful little dash. |
| 039 | Reef Turtle | Coral Tide | rare | heavy | Paddles the same slow loop around the reef each day and greets every fish it passes. |
| 040 | Inky Octopus | Coral Tide | rare | trickster | Changes colour to match the rocks and slips away through gaps no wider than a coin. |
| 041 | Hammerhead Pup | Coral Tide | epic | trickster | Swims in wide sweeps, swinging its head from side to side to check every corner of the reef. |
| 042 | Manta Glider | Coral Tide | epic | flyer | Flaps slow and wide like a kite in the breeze and does a lazy belly flip at the end of every loop. |
| 043 | Tusk Narwhal | Coral Tide | legendary | heavy | Breaks thin ice with a gentle tap of its tusk and sings to the reef in long, low whistles. |
| 044 | Highfin Orca | Coral Tide | legendary | heavy | Leads a whole family pod and plays tag with the biggest waves, leaping clear of the water to win. |
| 045 | Pearl Leviathan | Coral Tide | mythic | trickster | Shifts its huge coils sideways in a blink and polishes its pearl every night with soft sea foam. |
| 046 | Pine Bat | Pine Gorge | common | flyer | Flutters out at sunset in low, looping circles and squeaks to find its way between the pine trunks. |
| 047 | Night Moth | Pine Gorge | common | trickster | Flits toward any warm glow, then dodges away at the last moment as if it changed its mind. |
| 048 | Striped Skunk | Pine Gorge | common | runner | Polite and very tidy. It stamps its front feet as a warning, but would much rather just trot away. |
| 049 | Masked Raccoon | Pine Gorge | uncommon | jumper | Washes every snack in the stream before eating it, even the ones that were already clean. |
| 050 | Sugar Glider | Pine Gorge | uncommon | runner | Scampers up a trunk, leaps into the dark and lands on the next tree with a tiny pleased chirp. |
| 051 | Firefly Beetle | Pine Gorge | uncommon | trickster | Flashes secret signals to its friends and zips sideways whenever someone tries to read them. |
| 052 | Moon Owl | Pine Gorge | rare | flyer | Glides silently on wide wings and turns its head almost all the way round to keep an eye on you. |
| 053 | Gorge Possum | Pine Gorge | rare | runner | Plays dead when it is startled, peeks to see if you left, then scurries off as fast as it can. |
| 054 | Pine Marten | Pine Gorge | rare | runner | Races up and down the pines like a squirrel in a hurry and never seems to get tired. |
| 055 | Howl Wolf | Pine Gorge | epic | runner | Sings to the moon every night from the same rock and runs the gorge trails with long, easy strides. |
| 056 | Porcupine Grump | Pine Gorge | epic | runner | Huffs and puffs at everything, but secretly loves a good scratch behind the ears. |
| 057 | Midnight Puma | Pine Gorge | epic | runner | Moves without a sound across the cliff ledges and curls up in a sunny spot to sleep all day. |
| 058 | Antler Moose | Pine Gorge | legendary | runner | Munches water plants in the cold stream and shakes off icy drips like a giant wet dog. |
| 059 | Starback Boar | Pine Gorge | legendary | runner | Snuffles for truffles under the pines and squeals with joy whenever it finds one. |
| 060 | Nightveil Kitsune | Pine Gorge | mythic | runner | Plays hide and seek with travellers in the dark and leaves glowing pawprints for them to follow. |
| 061 | Ember Salamander | Obsidian Forge | common | runner | Scurries along the hot pipes and naps curled around the warmest rivet it can find. |
| 062 | Cinder Chick | Obsidian Forge | common | jumper | Follows anyone with a heat beam, peeping happily, sure they must be family. |
| 063 | Magma Slime | Obsidian Forge | uncommon | jumper | Bounces in gloopy hops and leaves warm footprints that cool into shiny black pebbles. |
| 064 | Coal Piglet | Obsidian Forge | uncommon | runner | Rolls in warm ash for fun and trots after the forge carts, oinking for treats. |
| 065 | Spark Gecko | Obsidian Forge | uncommon | runner | Runs straight up the walls and across the ceiling, chasing sparks as they float up from the anvils. |
| 066 | Lava Crab | Obsidian Forge | rare | runner | Scuttles sideways over the glowing cracks and clicks its claws like tiny hammers keeping time. |
| 067 | Bellows Beetle | Obsidian Forge | rare | trickster | Hides behind its own little clouds, dodges out the other side, then peeks back to see if you noticed. |
| 068 | Forge Golem Pup | Obsidian Forge | rare | jumper | Clanks around in happy hops, fetches dropped tools for the smiths and wags its stone tail with care. |
| 069 | Flare Fennec | Obsidian Forge | epic | runner | Dashes across the hot floor in zigzags so its paws never touch the same tile twice. |
| 070 | Kiln Tortoise | Obsidian Forge | epic | heavy | Plods through the forge one slow step at a time, and anything left on its shell comes out baked. |
| 071 | Ember Ram | Obsidian Forge | legendary | runner | Clatters up the steepest ledges on sure little hooves and loves to show off how high it can climb. |
| 072 | Cinder Griffin | Obsidian Forge | legendary | runner | Prefers running to flying and races the forge carts on its lion legs, wings tucked in tight. |
| 073 | Obsidian Drake | Obsidian Forge | mythic | runner | Hoards shiny bolts and nuts instead of gold and counts them every evening before it goes to sleep. |
| 074 | Anvil Bull | Obsidian Forge | mythic | runner | Stomps in rhythm with the smiths' hammers and snorts little smoke rings when it is pleased. |
| 075 | Solar Phoenix | Obsidian Forge | celestial | flyer | Circles low over the furnaces, and wherever its warm shadow passes, the frost melts into puddles. |
| 076 | Spore Snail | Mushroom Grotto | common | heavy | Leaves a faint glowing trail, so you can always see where it has been, if not where it went. |
| 077 | Cap Toad | Mushroom Grotto | common | jumper | Sits perfectly still until you look away, then hops off and hides among real mushrooms. |
| 078 | Glow Newt | Mushroom Grotto | uncommon | runner | Scurries through the dark tunnels and lights up brighter whenever it feels brave. |
| 079 | Pale Cavefish | Mushroom Grotto | uncommon | trickster | Senses the smallest ripple in its pool and slips sideways out of reach before your shadow arrives. |
| 080 | Frillgill Axolotl | Mushroom Grotto | rare | runner | Waddles off on stubby legs at surprising speed and wiggles its frills when it is happy. |
| 081 | Puffcap Frog | Mushroom Grotto | rare | jumper | Leaps from one mushroom cap to the next and uses the springy ones as trampolines. |
| 082 | Olm Drifter | Mushroom Grotto | epic | trickster | Can wait a very long time without moving, then twists away with one quick flick of its body. |
| 083 | Lantern Salamander | Mushroom Grotto | epic | runner | Leads lost explorers back to the exit, then scampers off before anyone can say thank you. |
| 084 | Fungus Tortoise | Mushroom Grotto | epic | heavy | So slow that mushrooms sprout on it while it walks. Snails often ride along for the view. |
| 085 | Hypno Chameleon | Mushroom Grotto | legendary | runner | Rolls one eye forward and one eye back, so it always knows exactly where you are. |
| 086 | Gilled Hellbender | Mushroom Grotto | legendary | runner | Wriggles along the bottom of cold streams and breathes through its wrinkly skin. |
| 087 | Myco Basilisk | Mushroom Grotto | mythic | runner | Struts around like a tiny king and sprints across the water on its back legs when it hurries. |
| 088 | Spore Dragon | Mushroom Grotto | mythic | runner | Gardens the grotto in its own way: every mushroom it naps beside grows twice as tall by morning. |
| 089 | Starlight Axolotl King | Mushroom Grotto | celestial | runner | Holds court in the deepest pool and wiggles its royal frills to welcome every newly thawed visitor. |
| 090 | Grotto Hydra | Mushroom Grotto | transcendent | heavy | Its three heads never agree on which way to go, so it walks slowly and argues the whole time. |
| 091 | Snow Penguin | Polar Observatory | common | runner | Belly-slides down every icy slope it finds and waddles straight back up to do it again. |
| 092 | Arctic Fox Kit | Polar Observatory | uncommon | runner | Pounces nose-first into the snow after sounds it hears below and comes up with a snowy face. |
| 093 | Puffin Scout | Polar Observatory | rare | runner | Marches up and down the roof as if it is in charge and reports every new block with a proud squawk. |
| 094 | Walrus Pup | Polar Observatory | epic | heavy | Hauls itself along the slabs and snores so loudly that frost falls off the railings. |
| 095 | Snow Hare | Polar Observatory | epic | jumper | Bounds across fresh snow in long zigzag leaps, and its white winter coat hides it perfectly. |
| 096 | Polar Bear Cub | Polar Observatory | legendary | jumper | Rolls down snowbanks on purpose, then bounces back to the top for another go, giggling all the way. |
| 097 | Beluga | Polar Observatory | legendary | heavy | Chats in clicks and whistles all day long and swims up close to anyone who will listen. |
| 098 | Musk Ox | Polar Observatory | legendary | runner | Huddles with its herd when the wind blows hard, then trots off again, steady and sure. |
| 099 | Aurora Reindeer | Polar Observatory | mythic | runner | Trots across the snow on wide hooves that never slip, leaving prints that shimmer for a moment. |
| 100 | Ice Wyvern | Polar Observatory | mythic | flyer | Sweeps low over the snow in wide circles, and each beat of its wings sprinkles fresh frost. |
| 101 | Comet Seal | Polar Observatory | celestial | heavy | Scoots along the ice on its belly and makes a wish on every shooting star it sees. |
| 102 | Star Mammoth | Polar Observatory | celestial | runner | Remembers the long winter before the first thaw and rumbles old songs to the younger pets at night. |
| 103 | Starlight Moth | Polar Observatory | celestial | trickster | Zigzags through the cold night air and darts aside whenever anyone tries to cup it in their hands. |
| 104 | Aurora Leviathan | Polar Observatory | transcendent | trickster | Ripples through the night sky in long, lazy waves and slips sideways the moment a heat beam finds it. |
| 105 | Eclipse Owlbear | Polar Observatory | transcendent | jumper | Sleeps for ages, then wakes with a hungry hoot and bounces around looking for honey and berries. |
| 106 | Shrine Sparrow | Sanctuary of the First Thaw | common | flyer | Flutters from lantern to lantern each morning and chirps until every bell in the shrine is awake. |
| 107 | Temple Mouse | Sanctuary of the First Thaw | uncommon | jumper | Sweeps the shrine steps with its tail every morning and leaves one crumb out as a thank-you. |
| 108 | Jade Carp | Sanctuary of the First Thaw | rare | trickster | Swims calm circles until something startles it, then flicks sideways in a flash of green. |
| 109 | Guardian Lion Pup | Sanctuary of the First Thaw | epic | runner | Practises its fiercest roar in front of the pond, but it always comes out as a squeak. |
| 110 | Cloud Crane | Sanctuary of the First Thaw | legendary | flyer | Bows to its reflection in the pond and flutters off in low, graceful arcs when anyone gets close. |
| 111 | Dream Tapir | Sanctuary of the First Thaw | mythic | runner | Plods along half asleep and hums lullabies through its stubby trunk until everyone nearby yawns. |
| 112 | Golden Monkey | Sanctuary of the First Thaw | mythic | jumper | Bounces between the roof beams, borrows hats for fun and always gives them back with a bow. |
| 113 | Halo Unicorn | Sanctuary of the First Thaw | celestial | runner | Gallops so lightly over the white stones that it leaves no hoofprints, only a little warm glow. |
| 114 | Moon Rabbit | Sanctuary of the First Thaw | celestial | jumper | Hops up the terrace steps by moonlight and leaves a tiny gift on the top step for whoever comes next. |
| 115 | Star Koi Dragon | Sanctuary of the First Thaw | celestial | trickster | Twists sideways through the spray of the falls and dives so smoothly it barely makes a ripple. |
| 116 | Sphinx Cat | Sanctuary of the First Thaw | transcendent | jumper | Naps in the warmest sunbeam with one eye open and hops down only for someone with a good story. |
| 117 | Seraph Owl | Sanctuary of the First Thaw | transcendent | flyer | Glides in slow, low circles over the sanctuary and coos softly to any pet that feels lost. |
| 118 | Templeback Tortoise | Sanctuary of the First Thaw | divine | heavy | Walks so gently that not one bell on its back ever rings. Little pets love to nap in its shade. |
| 119 | Dawnmane Qilin | Sanctuary of the First Thaw | divine | runner | Steps so lightly it crosses frozen ponds without a crack, and flowers open wherever it stops. |
| 120 | Lanternwhale | Sanctuary of the First Thaw | divine | heavy | Drifts through the sky as slowly as a cloud, and every pet below stops to watch its light pass by. |
