---@meta
-- LuaLS type definitions for Azerotchi (not loaded by WoW at runtime).

---@alias AzerotchiStage "egg"|"baby"|"adult"
---@alias AzerotchiSpeciesId "gryphon"|"wyvern"|"moonkin"|"whelpling"|"murloc"
---@alias AzerotchiEggChoice AzerotchiSpeciesId|"mystery"
---@alias AzerotchiWeightCategory "combat"|"fishing"|"questing"|"travel"
---@alias AzerotchiMoodState "grumpy"|"sleepy"|"hungry"|"happy"|"content"

---@class AzerotchiSpecies
---@field id AzerotchiSpeciesId
---@field name string
---@field eggName string
---@field faction? "Alliance"|"Horde"
---@field races string[]
---@field flavor string

---@class AzerotchiMysteryWeights
---@field combat number
---@field fishing number
---@field questing number
---@field travel number

---@class AzerotchiPet
---@field id string
---@field name string
---@field species AzerotchiEggChoice
---@field hatchedFromMystery boolean
---@field stage AzerotchiStage
---@field growthXP number
---@field fullness number
---@field energy number
---@field mood number
---@field isGrumpy boolean
---@field paused boolean
---@field createdAt number
---@field lastTickAt number
---@field lastPetAt number
---@field hatchedAt? number
---@field adultAt? number
---@field weights AzerotchiMysteryWeights

---@class AzerotchiTickResult
---@field elapsed number
---@field cappedElapsed number
---@field hatched boolean
---@field evolved boolean
---@field fromStage AzerotchiStage
---@field toStage AzerotchiStage
---@field species AzerotchiEggChoice
---@field becameGrumpy boolean
---@field recoveredGrumpy boolean

---@class AzerotchiSettings
---@field sharedPet boolean
---@field containedOnly boolean
---@field autoContainInCombat boolean
---@field calmCooldownSec number
---@field minimized boolean
---@field shellScale number
---@field point? string
---@field relPoint? string
---@field x? number
---@field y? number

---@class AzerotchiDB
---@field version integer
---@field nextPetNum integer
---@field settings AzerotchiSettings
---@field pets table<string, AzerotchiPet>
---@field petOrder string[]
---@field sharedPetId? string
---@field lastActivePetId? string
---@field activeByChar table<string, string>

---@type AzerotchiDB?
AzerotchiDB = nil

---@class AzerotchiSpeciesModule
---@field ORDER AzerotchiSpeciesId[]
---@field LIST table<AzerotchiSpeciesId, AzerotchiSpecies>
---@field Get fun(id: string): AzerotchiSpecies?
---@field IsValid fun(id: string): boolean
---@field GetAll fun(): AzerotchiSpecies[]
---@field GetAffinity fun(raceFile?: string, faction?: string): AzerotchiSpeciesId
---@field ResolveMystery fun(weights?: AzerotchiMysteryWeights, faction?: string): AzerotchiSpeciesId

---@class AzerotchiSimModule
---@field STAGE_BABY_XP number
---@field STAGE_ADULT_XP number
---@field MAX_OFFLINE_SECONDS number
---@field GRUMPY_ENTER_THRESHOLD number
---@field GRUMPY_EXIT_THRESHOLD number
---@field PET_COOLDOWN_SECONDS number
---@field Clamp fun(value: number, minVal: number, maxVal: number): number
---@field CreatePet fun(opts: { id: string, name?: string, species?: AzerotchiEggChoice, now?: number }): AzerotchiPet
---@field TickPet fun(pet: AzerotchiPet, now: number, opts?: { faction?: string, resting?: boolean }): AzerotchiTickResult
---@field Feed fun(pet: AzerotchiPet, amount?: number, now?: number): boolean
---@field Pet fun(pet: AzerotchiPet, now?: number): boolean
---@field Nap fun(pet: AzerotchiPet, amount?: number, now?: number): boolean
---@field AddGrowthXP fun(pet: AzerotchiPet, amount: number, category?: AzerotchiWeightCategory, now?: number, faction?: string): AzerotchiTickResult
---@field GetMoodState fun(pet: AzerotchiPet): AzerotchiMoodState
---@field GetStageProgress fun(pet: AzerotchiPet): number, number

---@class AzerotchiStoreModule
---@field SCHEMA_VERSION integer
---@field Now fun(): number
---@field GetCharKey fun(): string
---@field Init fun(now?: number): AzerotchiDB
---@field GetDB fun(): AzerotchiDB
---@field GetSettings fun(): AzerotchiSettings
---@field GetPet fun(petId?: string): AzerotchiPet?
---@field ListPets fun(): AzerotchiPet[]
---@field GetActivePetId fun(charKey?: string): string?
---@field GetActivePet fun(charKey?: string): AzerotchiPet?
---@field AdoptEgg fun(speciesChoice: AzerotchiEggChoice, name?: string, now?: number, charKey?: string): AzerotchiPet
---@field SetActivePet fun(petId: string, now?: number, charKey?: string): boolean
---@field SetSharedMode fun(enabled: boolean, now?: number, charKey?: string): boolean
---@field ActivateSessionPet fun(now?: number, charKey?: string): AzerotchiPet?
---@field TickActivePet fun(now?: number, opts?: { faction?: string, resting?: boolean, charKey?: string }): AzerotchiTickResult?
---@field Reset fun(now?: number): AzerotchiDB

---@class AzerotchiCommandsModule
---@field Register fun()
---@field Handle fun(msg?: string)

---@class AzerotchiNS
---@field Species AzerotchiSpeciesModule
---@field Sim AzerotchiSimModule
---@field Store AzerotchiStoreModule
---@field Commands AzerotchiCommandsModule
---@field Print fun(msg: string)
---@field OnPetUpdated fun(pet?: AzerotchiPet, result?: AzerotchiTickResult)
