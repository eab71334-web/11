extends Node

class_name GameMode


func teardown():
	pass


func setup():
	pass


func choose_palette(color_palette):
	return color_palette.get_random_palette()
