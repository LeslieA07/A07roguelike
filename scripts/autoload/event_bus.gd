extends Node
## 全局事件总线：只放跨场景信号，不放状态。

signal offering_changed(total: int, devout: int, defiant: int)
signal obsession_changed(stacks: int, max_stacks: int)
signal face_changed(face: int)
signal bots_passive_changed(passive: bool)
signal player_health_changed(current: int, maximum: int)
signal enemy_died(world_position: Vector2)
signal altar_offering(total: int)
signal run_event(text: String)
signal spirit_media_changed(amount: int)
signal run_items_changed(items: Array)
signal fire_changed(gauge: float, active: bool, time_left: float, lockout: float)
signal fire_triggered()
