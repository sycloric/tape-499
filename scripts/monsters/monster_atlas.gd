class_name MonsterAtlas
extends RefCounted
## Кадры анимаций монстров (атласы из Blender). Файл создан tools/art/pack_atlas.py.

const DATA := {
	"rage": {
		"idle": {
			"path": "res://assets/monsters/rage/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/rage/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/rage/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"draft": {
		"idle": {
			"path": "res://assets/monsters/draft/idle.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/draft/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/draft/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"echo": {
		"idle": {
			"path": "res://assets/monsters/echo/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/echo/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/echo/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"mannequin": {
		"poses": {
			"path": "res://assets/monsters/mannequin/poses.png",
			"frames": 6,
			"cols": 6,
			"rows": 1,
			"w": 384,
			"h": 384,
			"fps": 0.0,
			"loop": false
		},
		"attack": {
			"path": "res://assets/monsters/mannequin/attack.png",
			"frames": 12,
			"cols": 6,
			"rows": 2,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/mannequin/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"tenant": {
		"idle": {
			"path": "res://assets/monsters/tenant/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/tenant/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/tenant/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"puppeteer": {
		"idle": {
			"path": "res://assets/monsters/puppeteer/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"tremble": {
			"path": "res://assets/monsters/puppeteer/tremble.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/puppeteer/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/puppeteer/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"concierge": {
		"idle": {
			"path": "res://assets/monsters/concierge/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/concierge/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/concierge/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"rift": {
		"idle": {
			"path": "res://assets/monsters/rift/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/rift/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/rift/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"changeling": {
		"idle": {
			"path": "res://assets/monsters/changeling/idle.png",
			"frames": 24,
			"cols": 6,
			"rows": 4,
			"w": 384,
			"h": 384,
			"fps": 12.0,
			"loop": true
		},
		"attack": {
			"path": "res://assets/monsters/changeling/attack.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 384,
			"h": 384,
			"fps": 18.0,
			"loop": false
		},
		"jumpscare": {
			"path": "res://assets/monsters/changeling/jumpscare.jpg",
			"frames": 20,
			"cols": 5,
			"rows": 4,
			"w": 640,
			"h": 480,
			"fps": 26.0,
			"loop": false
		}
	},
	"keeper": {
		"idle": {
			"path": "res://assets/monsters/keeper/idle.png",
			"frames": 48,
			"cols": 6,
			"rows": 8,
			"w": 448,
			"h": 448,
			"fps": 12.0,
			"loop": true
		},
		"nod": {
			"path": "res://assets/monsters/keeper/nod.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 448,
			"h": 448,
			"fps": 12.0,
			"loop": false
		},
		"deny": {
			"path": "res://assets/monsters/keeper/deny.png",
			"frames": 16,
			"cols": 6,
			"rows": 3,
			"w": 448,
			"h": 448,
			"fps": 12.0,
			"loop": false
		}
	}
}


static func has_clip(id: String, clip: String) -> bool:
	return DATA.has(id) and DATA[id].has(clip)


static func clip(id: String, clip_name: String) -> Dictionary:
	if has_clip(id, clip_name):
		return DATA[id][clip_name]
	return {}


static func first_clip(id: String) -> String:
	if DATA.has(id) and not DATA[id].is_empty():
		return DATA[id].keys()[0]
	return ""
