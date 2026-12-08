class_name PIDController

var kp : float = 0.0
var ki = 0.0
var kd = 0.0
var prev = 0.0
var inte_d = 0.0
var minimum_clamp = -10
var maximum_clamp = 10
var prop_d
var diff_d
	
#p: The proportional value is the maximum amount of thrust that you want
#i: The Integral is the value that helps with accounting for a constant force against the value, like gravity or wind. It's not too helpful for this particular use case, but it's good to know for other use cases!
#d: The derivative is the modifier that helps dampen the movement so it doesn't overshoot or wobble around the target. It counteracts against the proportional force so it comes to a smooth stop.

func _init(p,i,d):
	self.kp = p
	self.ki = i 
	self.kd = d

func _set_range(minimum,maximum):
	self.minimum_clamp = minimum
	self.maximum_clamp = maximum

func _reset_integral():
	self.inte_d = 0.0

func sumval():
	return clamp(self.kp*prop_d + self.ki*inte_d + self.kd*diff_d,minimum_clamp,maximum_clamp);

func _update(err,dt):
	prop_d = err*self.kp 
	diff_d = (err - self.prev)/dt
	inte_d = self.inte_d + err*dt
	self.prev = err
	if(inte_d > self.maximum_clamp or inte_d < self.minimum_clamp):
		self._reset_integral()
	return clamp(self.kp*prop_d + self.ki*inte_d + self.kd*diff_d,minimum_clamp,maximum_clamp);
