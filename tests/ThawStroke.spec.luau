--!strict
local Stroke = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Logic.ThawStroke) :: any

return function(t: any)
	local O, X, Y = Vector3.zero, Vector3.xAxis, Vector3.yAxis

	t.test("the shard starts on the closest cut and follows either drag direction", function()
		for _, sign in { -1, 1 } do
			local c = Stroke.new()
			local hand = 3 * X * sign + Y * 0.25
			Stroke.move(c, O, hand, true)
			Stroke.consider(c, 4 * Y, X, 10)
			Stroke.consider(c, O, -X, 4)
			Stroke.consider(c, -4 * Y, X, 10)
			t.expect(c.at == 2 * X * sign).toBe(true)
			t.expect(c.tangent == X * sign).toBe(true)
		end
	end)

	t.test("a line completing on lift remembers its last drag through a pause", function()
		local c = Stroke.new()
		Stroke.move(c, 2 * Y, Y, false)
		Stroke.begin(c)
		Stroke.move(c, Y, Y, false)
		Stroke.move(c, Y, nil, true)
		Stroke.consider(c, O, Y, 6)
		t.expect(c.at == Y and c.tangent == -Y).toBe(true)
		Stroke.begin(c)
		Stroke.move(c, nil, O, true)
		Stroke.consider(c, O, Y, 6)
		t.expect(c.at == O and c.tangent == Y).toBe(true)
	end)

	t.test("idle, re-entry and retracing a closed seam produce no contact", function()
		local c = Stroke.new()
		for i = 1, 1000 do
			Stroke.begin(c)
			Stroke.consider(c, O, X, 8)
			t.expect(c.at == nil).toBe(true)
			local gain = i % 2 == 1
			Stroke.move(c, O, X * 0.5, gain)
			Stroke.consider(c, O, X, 8)
			t.expect((c.at == X * 0.5) == gain).toBe(true)
		end
	end)

	t.test("restored cuts stay quiet, a local cut survives reveal and resize until rollback", function()
		local seals = {}
		local fresh, pinned = Stroke.seal(seals, 1, true, true)
		t.expect(not fresh and not pinned).toBe(true)
		Stroke.seal(seals, 2, false, false)
		local resized = seals
		fresh, pinned = Stroke.seal(resized, 2, true, true)
		t.expect(fresh and pinned).toBe(true)
		fresh, pinned = Stroke.seal(resized, 2, true, false)
		t.expect(not fresh and pinned).toBe(true)
		fresh, pinned = Stroke.seal(resized, 2, false, true)
		t.expect(not fresh and not pinned).toBe(true)
		fresh, pinned = Stroke.seal(resized, 2, true, false)
		t.expect(not fresh and not pinned).toBe(true)
	end)

	t.test("the raised lip stays inside the groove, settles once and never flashes back", function()
		local b, a, w, t0 = Stroke.look(-1)
		for i = 0, 1000 do
			local bed, shade, lip, alpha = Stroke.look(i / 1000 * Stroke.LIFE)
			t.expect(lip > 0 and lip < bed and bed <= b and lip <= w and bed <= 1).toBe(true)
			t.expect(alpha >= t0 and shade >= a and shade <= 1 and alpha <= 1 and t0 >= 0).toBe(true)
			b, a, w, t0 = bed, shade, lip, alpha
		end
		local bed, shade, lip, alpha = Stroke.look(1000)
		t.expect(bed == b and shade == a and lip == w and alpha == t0).toBe(true)
	end)
end
