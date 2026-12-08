extends Node

signal character_landed(character: Character, position: Vector2, ground_body: PhysicsBody2D)
signal impact(impacts)

signal arena_ready
signal arena_ended(winner: Character)
signal before_arena_destroyed
signal character_died(character: Character, reason: Character.DeathReason)
