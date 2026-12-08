extends Node

var arena: ArenaLevel
var background_shadow_canvas: BackgroundShadowCanvas
var particle_canvas: ParticleCanvas
var explosion_manager: ExplosionManager
var seeded_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var state_sync_manager: StateSyncManager = null

var online := false
var hosting := true
# var player_slots = []
# var player_data = {}

var match_data := MatchData.new()
