--!strict

local MusicClockService = require(script.Services.MusicClockService)

local clock = MusicClockService.new()
script.Destroying:Once(clock.Destroy)
clock.StartDemoLoop()
print("[BloxHero] context=server event=initialized")
