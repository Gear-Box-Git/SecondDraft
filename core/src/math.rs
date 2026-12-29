//! Deterministic vector maths. Trigonometry goes through `libm` so Windows and Linux agree bit for bit.
use serde::{Deserialize, Serialize};
use std::ops::{Add, AddAssign, Mul, Neg, Sub, SubAssign};

pub const PI: f32 = std::f32::consts::PI;
pub fn sin(x: f32) -> f32 {
    libm::sinf(x)
}
pub fn cos(x: f32) -> f32 {
    libm::cosf(x)
}
pub fn atan2(y: f32, x: f32) -> f32 {
    libm::atan2f(y, x)
}
pub fn asin(x: f32) -> f32 {
    libm::asinf(x.clamp(-1.0, 1.0))
}
pub fn exp(x: f32) -> f32 {
    libm::expf(x)
}
pub fn pow(x: f32, y: f32) -> f32 {
    libm::powf(x, y)
}
/// Wraps to (-PI, PI].
pub fn wrap(mut a: f32) -> f32 {
    while a > PI {
        a -= 2.0 * PI
    }
    while a <= -PI {
        a += 2.0 * PI
    }
    a
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct V3 {
    pub x: f32,
    pub y: f32,
    pub z: f32,
}
pub const fn v3(x: f32, y: f32, z: f32) -> V3 {
    V3 { x, y, z }
}
impl V3 {
    pub const ZERO: V3 = v3(0.0, 0.0, 0.0);
    pub fn dot(self, o: V3) -> f32 {
        self.x * o.x + self.y * o.y + self.z * o.z
    }
    pub fn cross(self, o: V3) -> V3 {
        v3(self.y * o.z - self.z * o.y, self.z * o.x - self.x * o.z, self.x * o.y - self.y * o.x)
    }
    pub fn len(self) -> f32 {
        self.dot(self).sqrt()
    }
    pub fn dist(self, o: V3) -> f32 {
        (self - o).len()
    }
    pub fn norm(self) -> V3 {
        let l = self.len();
        if l < 1e-6 {
            v3(1.0, 0.0, 0.0)
        } else {
            self * (1.0 / l)
        }
    }
}
impl Add for V3 {
    type Output = V3;
    fn add(self, o: V3) -> V3 {
        v3(self.x + o.x, self.y + o.y, self.z + o.z)
    }
}
impl Sub for V3 {
    type Output = V3;
    fn sub(self, o: V3) -> V3 {
        v3(self.x - o.x, self.y - o.y, self.z - o.z)
    }
}
impl Mul<f32> for V3 {
    type Output = V3;
    fn mul(self, s: f32) -> V3 {
        v3(self.x * s, self.y * s, self.z * s)
    }
}
impl Neg for V3 {
    type Output = V3;
    fn neg(self) -> V3 {
        self * -1.0
    }
}
impl AddAssign for V3 {
    fn add_assign(&mut self, o: V3) {
        *self = *self + o
    }
}
impl SubAssign for V3 {
    fn sub_assign(&mut self, o: V3) {
        *self = *self - o
    }
}

/// Ship attitude: yaw about +y (0 = facing +x, positive turns towards +z), pitch raises the bow.
/// Ships never roll in the rules; the renderer may bank them for looks.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Attitude {
    pub yaw: f32,
    pub pitch: f32,
}
impl Attitude {
    /// (forward, up, starboard) unit vectors. Right handed with x forward, y up, z starboard.
    pub fn axes(self) -> (V3, V3, V3) {
        let (sy, cy, sp, cp) = (sin(self.yaw), cos(self.yaw), sin(self.pitch), cos(self.pitch));
        let f = v3(cp * cy, sp, cp * sy);
        let s = v3(-sy, 0.0, cy);
        let u = s.cross(f);
        (f, u, s)
    }
    pub fn to_world(self, l: V3) -> V3 {
        let (f, u, s) = self.axes();
        f * l.x + u * l.y + s * l.z
    }
    pub fn to_local(self, w: V3) -> V3 {
        let (f, u, s) = self.axes();
        v3(w.dot(f), w.dot(u), w.dot(s))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn axes_are_right_handed_and_invert() {
        let a = Attitude { yaw: 0.7, pitch: 0.2 };
        let (f, u, s) = a.axes();
        assert!((f.cross(u) - s).len() < 1e-5 && u.y > 0.9);
        let p = v3(3.0, -2.0, 5.0);
        assert!((a.to_local(a.to_world(p)) - p).len() < 1e-4);
    }
}
