// In a fixed cohort the denominator includes runs which ended without the event.
// Use the report's lower order statistic. Infinity means not observed in this run.
export function milestoneTimes(results, key) {
	return results.map(({ ev }) => ev[key] ?? Infinity);
}

export function rareCatchSummary(results) {
	const times = milestoneTimes(results, "firstLegendary").sort((a, b) => a - b);
	const at = (p) => times[Math.floor(p * (times.length - 1))];
	let reached = 0;
	let without = 0;
	for (const { ev } of results) {
		if (!Number.isFinite(ev.zone8)) continue;
		reached++;
		if ((ev.firstLegendary ?? Infinity) > ev.zone8) without++;
	}
	return {
		caught: times.filter(Number.isFinite).length,
		reached, without, p50: at(0.5), p90: at(0.9), p99: at(0.99),
	};
}
