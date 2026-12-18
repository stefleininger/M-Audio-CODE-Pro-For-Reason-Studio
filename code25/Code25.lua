--------------------------------------------------
-- M-AUDIO CODE 25 PRO — CONTRÔLEUR REASON REMOTE
--
-- Protocole SysEx spécifique au Code 25 :
--   F0 00 01 05 7F 31 xx 6D 00 01 01 F7  = xx est l'octet correspondant au clavier M-Audio (0x04 pour le Code 25)
--   F0 00 01 05 7F 31 04 6D 00 01 01 F7  = Ouvrir la session SysEx
--   F0 00 01 05 7F 31 04 6D 00 01 00 F7  = Fermer la session SysEx
--   Commande 67 (0x43)                     = Écriture LED / paramètre
--   Commande 68 (0x44)                     = Lecture état / adresse
--   Commande 69 (0x45)                     = Réponse contrôleur
--
-- Ports MIDI typiques (vérifiés via sonde / SendSX) :
--   Port 1 = Contrôle principal / notes / CC
--   Port 2 = Port dédié aux trames SysEx LED (LED_OUTPUT_PORT)
--   Port 3 = Transport / HUI selon configuration
--------------------------------------------------

--------------------------------------------------
-- 1. CONSTANTES, ADRESSES LED ET PALETTES
--------------------------------------------------

-- Port de sortie utilisé par remote_deliver_midi pour expédier la file SysEx
local LED_OUTPUT_PORT = 2

-- Adresses SysEx HI / LO des 4 boutons de mode XY (boutons matériels 17 à 20)
local BTN17_OFF_HI, BTN17_OFF_LO = 0x03, 0x4C
local BTN17_ON_HI,  BTN17_ON_LO  = 0x03, 0x4D

local BTN18_OFF_HI, BTN18_OFF_LO = 0x03, 0x5A
local BTN18_ON_HI,  BTN18_ON_LO  = 0x03, 0x5B

local BTN19_OFF_HI, BTN19_OFF_LO = 0x03, 0x68
local BTN19_ON_HI,  BTN19_ON_LO  = 0x03, 0x69

local BTN20_OFF_HI, BTN20_OFF_LO = 0x03, 0x76
local BTN20_ON_HI,  BTN20_ON_LO  = 0x03, 0x77

-- Palette de couleurs pour les boutons (LED_BUTTONS et boutons de mode 17-20)
local COLOR_OFF     = 0x00
local COLOR_GREEN   = 0x01
local COLOR_CYAN    = 0x02
local COLOR_BLUE    = 0x03
local COLOR_MAGENTA = 0x04
local COLOR_RED     = 0x05
local COLOR_YELLOW  = 0x06
local COLOR_WHITE   = 0x07

-- Palette de couleurs pour les 16 pads physiques (0x00 à 0x0D)
local PAD_COLOR_OFF        = 0x00
local PAD_COLOR_CHARTREUSE = 0x01
local PAD_COLOR_GREEN      = 0x02
local PAD_COLOR_AQUA       = 0x03
local PAD_COLOR_CYAN       = 0x04
local PAD_COLOR_AZURA      = 0x05
local PAD_COLOR_BLUE       = 0x06
local PAD_COLOR_VIOLET     = 0x07
local PAD_COLOR_MAGENTA    = 0x08
local PAD_COLOR_ROSE       = 0x09
local PAD_COLOR_RED        = 0x0A
local PAD_COLOR_ORANGE     = 0x0B
local PAD_COLOR_YELLOW     = 0x0C
local PAD_COLOR_WHITE      = 0x0D

-- Identifiants des 4 modes du pavé tactile XY
local MODE_SYNTH = 1
local MODE_FX    = 2
local MODE_COMBI = 3
local MODE_PERF  = 4

-- Seuil anti-jitter sur le pad XY (en unités MIDI 0..127) :
--   1 = très sensible, 2 = équilibré, 3 = très filtré, 4 = mouvements plus grossiers
local XY_THRESHOLD = 2

--------------------------------------------------
-- 2. TABLES DE CONFIGURATION MATÉRIELLE
--------------------------------------------------

-- Boutons 1 à 16 : adresses OFF/ON, couleurs d'état et cache (index / last_on)
-- pour éviter de renvoyer une trame SysEx si l'état n'a pas changé.
local LED_BUTTONS = {
    { name = "Button 1",  off_hi = 0x01, off_lo = 0x6C, on_hi = 0x01, on_lo = 0x6D, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 2",  off_hi = 0x01, off_lo = 0x7A, on_hi = 0x01, on_lo = 0x7B, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 3",  off_hi = 0x02, off_lo = 0x08, on_hi = 0x02, on_lo = 0x09, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 4",  off_hi = 0x02, off_lo = 0x16, on_hi = 0x02, on_lo = 0x17, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 5",  off_hi = 0x02, off_lo = 0x24, on_hi = 0x02, on_lo = 0x25, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 6",  off_hi = 0x02, off_lo = 0x32, on_hi = 0x02, on_lo = 0x33, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 7",  off_hi = 0x02, off_lo = 0x40, on_hi = 0x02, on_lo = 0x41, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 8",  off_hi = 0x02, off_lo = 0x4E, on_hi = 0x02, on_lo = 0x4F, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 9",  off_hi = 0x02, off_lo = 0x5C, on_hi = 0x02, on_lo = 0x5D, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 10", off_hi = 0x02, off_lo = 0x6A, on_hi = 0x02, on_lo = 0x6B, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 11", off_hi = 0x02, off_lo = 0x78, on_hi = 0x02, on_lo = 0x79, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 12", off_hi = 0x03, off_lo = 0x06, on_hi = 0x03, on_lo = 0x07, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 13", off_hi = 0x03, off_lo = 0x14, on_hi = 0x03, on_lo = 0x15, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 14", off_hi = 0x03, off_lo = 0x22, on_hi = 0x03, on_lo = 0x23, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 15", off_hi = 0x03, off_lo = 0x30, on_hi = 0x03, on_lo = 0x31, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
    { name = "Button 16", off_hi = 0x03, off_lo = 0x3E, on_hi = 0x03, on_lo = 0x3F, color_on = COLOR_GREEN, color_off = COLOR_OFF, index = nil, last_on = nil },
}

-- Retour LED des 16 pads pour Kong Drum Designer :
--   idle = blanc au repos, hit = orange lors d'un impact ("Pad X Hit Indication").
--   Ces items ne sont pas dans `items` de départ et sont ajoutés par registerPadHitItems().
local KONG_PAD_LED_CONFIG = {
    { name = "Pad 1 Hit Indication",  off_hi = 0x00, off_lo = 0x3C, on_hi = 0x00, on_lo = 0x3C, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 2 Hit Indication",  off_hi = 0x00, off_lo = 0x47, on_hi = 0x00, on_lo = 0x47, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 3 Hit Indication",  off_hi = 0x00, off_lo = 0x52, on_hi = 0x00, on_lo = 0x52, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 4 Hit Indication",  off_hi = 0x00, off_lo = 0x5D, on_hi = 0x00, on_lo = 0x5D, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 5 Hit Indication",  off_hi = 0x00, off_lo = 0x68, on_hi = 0x00, on_lo = 0x68, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 6 Hit Indication",  off_hi = 0x00, off_lo = 0x73, on_hi = 0x00, on_lo = 0x73, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 7 Hit Indication",  off_hi = 0x00, off_lo = 0x7E, on_hi = 0x00, on_lo = 0x7E, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 8 Hit Indication",  off_hi = 0x01, off_lo = 0x09, on_hi = 0x01, on_lo = 0x09, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 9 Hit Indication",  off_hi = 0x01, off_lo = 0x14, on_hi = 0x01, on_lo = 0x14, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 10 Hit Indication", off_hi = 0x01, off_lo = 0x1F, on_hi = 0x01, on_lo = 0x1F, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 11 Hit Indication", off_hi = 0x01, off_lo = 0x2A, on_hi = 0x01, on_lo = 0x2A, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 12 Hit Indication", off_hi = 0x01, off_lo = 0x35, on_hi = 0x01, on_lo = 0x35, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 13 Hit Indication", off_hi = 0x01, off_lo = 0x40, on_hi = 0x01, on_lo = 0x40, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 14 Hit Indication", off_hi = 0x01, off_lo = 0x4B, on_hi = 0x01, on_lo = 0x4B, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 15 Hit Indication", off_hi = 0x01, off_lo = 0x56, on_hi = 0x01, on_lo = 0x56, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Pad 16 Hit Indication", off_hi = 0x01, off_lo = 0x61, on_hi = 0x01, on_lo = 0x61, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
}

-- Retour LED des pads piloté par l'activation/impact des canaux/instruments dans Redrum :
--   idle = blanc au repos, hit = orange lors de l'activation.
local REDRUM_PAD_LED_CONFIG = {
    { name = "Redrum 1 Hit",  off_hi = 0x00, off_lo = 0x3C, on_hi = 0x00, on_lo = 0x3C, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 2 Hit",  off_hi = 0x00, off_lo = 0x47, on_hi = 0x00, on_lo = 0x47, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 3 Hit",  off_hi = 0x00, off_lo = 0x52, on_hi = 0x00, on_lo = 0x52, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 4 Hit",  off_hi = 0x00, off_lo = 0x5D, on_hi = 0x00, on_lo = 0x5D, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 5 Hit",  off_hi = 0x00, off_lo = 0x68, on_hi = 0x00, on_lo = 0x68, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 6 Hit",  off_hi = 0x00, off_lo = 0x73, on_hi = 0x00, on_lo = 0x73, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 7 Hit",  off_hi = 0x00, off_lo = 0x7E, on_hi = 0x00, on_lo = 0x7E, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 8 Hit",  off_hi = 0x01, off_lo = 0x09, on_hi = 0x01, on_lo = 0x09, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 9 Hit",  off_hi = 0x01, off_lo = 0x14, on_hi = 0x01, on_lo = 0x14, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Redrum 10 Hit", off_hi = 0x01, off_lo = 0x1F, on_hi = 0x01, on_lo = 0x1F, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
}

-- Retour LED des pads piloté par l'activation des steps dans Thor :
--   idle = blanc au repos, hit = orange lors de l'activation.
local THOR_PAD_LED_CONFIG = {
    { name = "Thor Step 1",  off_hi = 0x00, off_lo = 0x3C, on_hi = 0x00, on_lo = 0x3C, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 2",  off_hi = 0x00, off_lo = 0x47, on_hi = 0x00, on_lo = 0x47, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 3",  off_hi = 0x00, off_lo = 0x52, on_hi = 0x00, on_lo = 0x52, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 4",  off_hi = 0x00, off_lo = 0x5D, on_hi = 0x00, on_lo = 0x5D, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 5",  off_hi = 0x00, off_lo = 0x68, on_hi = 0x00, on_lo = 0x68, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 6",  off_hi = 0x00, off_lo = 0x73, on_hi = 0x00, on_lo = 0x73, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 7",  off_hi = 0x00, off_lo = 0x7E, on_hi = 0x00, on_lo = 0x7E, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 8",  off_hi = 0x01, off_lo = 0x09, on_hi = 0x01, on_lo = 0x09, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 9",  off_hi = 0x01, off_lo = 0x14, on_hi = 0x01, on_lo = 0x14, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 10", off_hi = 0x01, off_lo = 0x1F, on_hi = 0x01, on_lo = 0x1F, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 11", off_hi = 0x01, off_lo = 0x2A, on_hi = 0x01, on_lo = 0x2A, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 12", off_hi = 0x01, off_lo = 0x35, on_hi = 0x01, on_lo = 0x35, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 13", off_hi = 0x01, off_lo = 0x40, on_hi = 0x01, on_lo = 0x40, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 14", off_hi = 0x01, off_lo = 0x4B, on_hi = 0x01, on_lo = 0x4B, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 15", off_hi = 0x01, off_lo = 0x56, on_hi = 0x01, on_lo = 0x56, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
    { name = "Thor Step 16", off_hi = 0x01, off_lo = 0x61, on_hi = 0x01, on_lo = 0x61, idle = PAD_COLOR_WHITE, hit = PAD_COLOR_ORANGE },
}

-- Correspondance complète des 4 modes XY :
--   Button 17 (CC 28) = SYNTH (Macro X / Y)   -> Vert
--   Button 18 (CC 29) = FX    (FX X / Y)      -> Cyan
--   Button 19 (CC 30) = COMBI (Combi X / Y)   -> Bleu
--   Button 20 (CC 31) = PERF  (Perf X / Y)    -> Magenta
local XY_MODE_TARGETS = {
    [MODE_SYNTH] = { x = "Macro X", y = "Macro Y", cc = 28, off_hi = BTN17_OFF_HI, off_lo = BTN17_OFF_LO, color = COLOR_GREEN },
    [MODE_FX]    = { x = "FX X",    y = "FX Y",    cc = 29, off_hi = BTN18_OFF_HI, off_lo = BTN18_OFF_LO, color = COLOR_CYAN },
    [MODE_COMBI] = { x = "Combi X", y = "Combi Y", cc = 30, off_hi = BTN19_OFF_HI, off_lo = BTN19_OFF_LO, color = COLOR_BLUE },
    [MODE_PERF]  = { x = "Perf X",  y = "Perf Y",  cc = 31, off_hi = BTN20_OFF_HI, off_lo = BTN20_OFF_LO, color = COLOR_MAGENTA },
}

--------------------------------------------------
-- 3. VARIABLES D'ÉTAT RUNTIME
--------------------------------------------------

-- File FIFO des messages SysEx LED prêts à être envoyés par remote_deliver_midi
local pendingLedMessages = {}

-- Dictionnaire [item_index] -> configuration LED du pad (Kong ou Redrum)
local PAD_HIT_ITEMS = {}

-- Table [mode] -> { x = item_index, y = item_index } pour le routage XY
local g_xy_indexes = {}

-- Mode XY actif au démarrage
local currentMode = MODE_SYNTH

-- Dernières valeurs validées (après filtrage anti-jitter) du pad XY
local xyState = { x = 0, y = 0 }

--------------------------------------------------
-- 4. MOTEUR SYSEX & FILE D'ENVOI LED
--------------------------------------------------

-- Construit un événement MIDI SysEx d'écriture LED (commande 0x67) de 16 octets
local function code25_led(addr_hi, addr_lo, color)
    return remote.make_midi(string.format(
        "F0 00 01 05 7F 31 04 67 00 00 00 %02X %02X 00 %02X F7",
        addr_hi,
        addr_lo,
        color
    ))
end

-- Ajoute une trame LED en fin de file (elle sera écoulée selon max_bytes sur LED_OUTPUT_PORT)
local function queueLed(addr_hi, addr_lo, color)
    table.insert(pendingLedMessages, code25_led(addr_hi, addr_lo, color))
end

--------------------------------------------------
-- 5. MOTEUR LED BOUTONS & PADS
--------------------------------------------------

-- Ajoute à `items` les entrées de retour LED non encore déclarées (ex. Kong Hit Indication)
local function registerPadHitItems(items)
    for _, list in ipairs({ KONG_PAD_LED_CONFIG, REDRUM_PAD_LED_CONFIG, THOR_PAD_LED_CONFIG }) do
        for _, cfg in ipairs(list) do
            if not cfg.skip_register then
                table.insert(items, {
                    name = cfg.name,
                    input = "value",
                    output = "value",
                    min = 0,
                    max = 1,
                })
            end
            cfg.item_name = cfg.name
        end
    end
end

-- Associe chaque nom d'item à son index numérique dans `items` (boutons, pads et paires XY)
local function resolveControlIndexes(items)
    PAD_HIT_ITEMS = {}
    g_xy_indexes = {}

    for _, btn in ipairs(LED_BUTTONS) do
        btn.index = nil
    end
    for _, list in ipairs({ KONG_PAD_LED_CONFIG, REDRUM_PAD_LED_CONFIG, THOR_PAD_LED_CONFIG }) do
        for _, cfg in ipairs(list) do
            cfg.index = nil
            cfg.last_hit = nil
        end
    end

    for i, item in ipairs(items) do
        for _, btn in ipairs(LED_BUTTONS) do
            if item.name == btn.name then
                btn.index = i
            end
        end

        for _, list in ipairs({ KONG_PAD_LED_CONFIG, REDRUM_PAD_LED_CONFIG, THOR_PAD_LED_CONFIG }) do
            for _, cfg in ipairs(list) do
                if item.name == cfg.name then
                    cfg.index = i
                    PAD_HIT_ITEMS[i] = cfg
                end
            end
        end

        for mode, pair in pairs(XY_MODE_TARGETS) do
            g_xy_indexes[mode] = g_xy_indexes[mode] or {}
            if item.name == pair.x then
                g_xy_indexes[mode].x = i
            elseif item.name == pair.y then
                g_xy_indexes[mode].y = i
            end
        end
    end
end

-- Met en file la couleur LED d'un bouton (1 à 16) uniquement si son état booléen a changé
local function queueButtonLedState(btn, is_on)
    if btn.last_on == is_on then
        return
    end
    btn.last_on = is_on

    local color = is_on and btn.color_on or btn.color_off
    queueLed(btn.off_hi, btn.off_lo, color)
    queueLed(btn.on_hi, btn.on_lo, color)
end

-- Lit la valeur courante d'un item bouton dans Reason et retourne un booléen (> 0 = actif)
local function readButtonIsOn(btn)
    if btn.index == nil then
        return false
    end
    local val = remote.get_item_value(btn.index)
    return (tonumber(val) or 0) > 0
end

-- Recherche la configuration du bouton LED correspondant à un index d'item Reason
local function findLedButtonByIndex(idx)
    for _, btn in ipairs(LED_BUTTONS) do
        if btn.index == idx then
            return btn
        end
    end
    return nil
end

-- Applique l'état actif/repos d'un pad (blanc au repos, orange quand actif) si l'état a changé
local function applyPadLedState(pad, item_index)
    local val = tonumber(remote.get_item_value(item_index)) or 0
    local is_hit = val > 0
    if pad.last_hit == is_hit then
        return
    end
    pad.last_hit = is_hit

    if is_hit then
        queueLed(pad.on_hi, pad.on_lo, pad.hit)
    else
        queueLed(pad.off_hi, pad.off_lo, pad.idle)
    end
end

-- Force l'extinction initiale de tous les boutons 1 à 16 au démarrage de la surface
local function initLedButtons()
    for _, btn in ipairs(LED_BUTTONS) do
        btn.last_on = nil
        queueButtonLedState(btn, false)
    end
end

-- Initialise les 16 pads (Kong et Redrum) à leur couleur de repos (blanc) au démarrage
local function initPadLeds()
    for _, list in ipairs({ KONG_PAD_LED_CONFIG, REDRUM_PAD_LED_CONFIG, THOR_PAD_LED_CONFIG }) do
        for _, pad in ipairs(list) do
            pad.last_hit = false
            queueLed(pad.off_hi, pad.off_lo, pad.idle)
        end
    end
end

--------------------------------------------------
-- 6. MOTEUR PAD XY & SÉLECTION DE MODE
--------------------------------------------------

-- Envoie les valeurs courantes X et Y vers les items Macro / FX / Combi / Perf du mode actif
local function routeXY()
    local target = g_xy_indexes[currentMode]
    if not target then
        return
    end

    if target.x then
        remote.handle_input({ item = target.x, value = xyState.x })
    end
    if target.y then
        remote.handle_input({ item = target.y, value = xyState.y })
    end
end

-- Bascule le mode XY actif, réinitialise X/Y et met à jour les LEDs des boutons de mode (17-20)
local function setMode(mode)
    currentMode = mode
    xyState.x = 0
    xyState.y = 0

    -- Éteint les états OFF et prépare les états ON de référence pour chaque bouton de mode
    queueLed(BTN17_OFF_HI, BTN17_OFF_LO, COLOR_OFF)
    queueLed(BTN17_ON_HI,  BTN17_ON_LO,  COLOR_GREEN)
    queueLed(BTN18_OFF_HI, BTN18_OFF_LO, COLOR_OFF)
    queueLed(BTN18_ON_HI,  BTN18_ON_LO,  COLOR_CYAN)
    queueLed(BTN19_OFF_HI, BTN19_OFF_LO, COLOR_OFF)
    queueLed(BTN19_ON_HI,  BTN19_ON_LO,  COLOR_BLUE)
    queueLed(BTN20_OFF_HI, BTN20_OFF_LO, COLOR_OFF)
    queueLed(BTN20_ON_HI,  BTN20_ON_LO,  COLOR_MAGENTA)

    -- Allume la LED du mode sélectionné avec sa couleur dédiée
    local active = XY_MODE_TARGETS[mode]
    if active then
        queueLed(active.off_hi, active.off_lo, active.color)
    end
end

-- Filtre les micro-variations (jitter) sur l'axe X ou Y avant de déclencher routeXY()
local function handleXyAxis(axis_key, new_value)
    if math.abs(new_value - xyState[axis_key]) < XY_THRESHOLD then
        return true
    end
    xyState[axis_key] = new_value
    routeXY()
    return true
end

--------------------------------------------------
-- 7. CALLBACKS REASON REMOTE
--------------------------------------------------

-- Point d'entrée principal : déclare les items, les entrées MIDI auto, résout les index
-- et initialise les modes et les LEDs.
function remote_init(manufacturer, model)
    local items = {
        { name = "Back Button",    input = "button" },
        { name = "Forward Button", input = "button" },
        { name = "Stop Button",    input = "button" },
        { name = "Play Button",    input = "button" },
        { name = "Rec Button",     input = "button" },

        { name = "Button 1",  input = "button", output = "value" },
        { name = "Button 2",  input = "button", output = "value" },
        { name = "Button 3",  input = "button", output = "value" },
        { name = "Button 4",  input = "button", output = "value" },
        { name = "Button 5",  input = "button", output = "value" },
        { name = "Fader 1",   input = "value",  min = 0, max = 127 },
        { name = "Fader 2",   input = "value",  min = 0, max = 127 },
        { name = "Fader 3",   input = "value",  min = 0, max = 127 },
        { name = "Fader 4",   input = "value",  min = 0, max = 127 },
        { name = "Fader 5",   input = "value",  min = 0, max = 127 },
        { name = "Knob 1",    input = "value",  min = 0, max = 127 },
        { name = "Knob 2",    input = "value",  min = 0, max = 127 },
        { name = "Knob 3",    input = "value",  min = 0, max = 127 },
        { name = "Knob 4",    input = "value",  min = 0, max = 127 },

        { name = "Button 6",  input = "button", output = "value" },
        { name = "Button 7",  input = "button", output = "value" },
        { name = "Button 8",  input = "button", output = "value" },
        { name = "Button 9",  input = "button", output = "value" },
        { name = "Button 10", input = "button", output = "value" },
        { name = "Fader 6",   input = "value",  min = 0, max = 127 },
        { name = "Fader 7",   input = "value",  min = 0, max = 127 },
        { name = "Fader 8",   input = "value",  min = 0, max = 127 },
        { name = "Fader 9",   input = "value",  min = 0, max = 127 },
        { name = "Fader 10",  input = "value",  min = 0, max = 127 },
        { name = "Knob 5",    input = "value",  min = 0, max = 127 },
        { name = "Knob 6",    input = "value",  min = 0, max = 127 },
        { name = "Knob 7",    input = "value",  min = 0, max = 127 },
        { name = "Knob 8",    input = "value",  min = 0, max = 127 },

        { name = "Button 11", input = "button", output = "value" },
        { name = "Button 12", input = "button", output = "value" },
        { name = "Button 13", input = "button", output = "value" },
        { name = "Button 14", input = "button", output = "value" },
        { name = "Button 15", input = "button", output = "value" },
        { name = "Fader 11",  input = "value",  min = 0, max = 127 },
        { name = "Fader 12",  input = "value",  min = 0, max = 127 },
        { name = "Fader 13",  input = "value",  min = 0, max = 127 },
        { name = "Fader 14",  input = "value",  min = 0, max = 127 },
        { name = "Fader 15",  input = "value",  min = 0, max = 127 },
        { name = "Knob 9",    input = "value",  min = 0, max = 127 },
        { name = "Knob 10",   input = "value",  min = 0, max = 127 },
        { name = "Knob 11",   input = "value",  min = 0, max = 127 },
        { name = "Knob 12",   input = "value",  min = 0, max = 127 },

        { name = "Button 16", input = "button", output = "value" },
        { name = "Button 17", input = "button" },
        { name = "Button 18", input = "button" },
        { name = "Button 19", input = "button" },
        { name = "Button 20", input = "button" },
        { name = "Fader 16",  input = "value",  min = 0, max = 127 },
        { name = "Fader 17",  input = "value",  min = 0, max = 127 },
        { name = "Fader 18",  input = "value",  min = 0, max = 127 },
        { name = "Fader 19",  input = "value",  min = 0, max = 127 },
        { name = "Fader 20",  input = "value",  min = 0, max = 127 },
        { name = "Knob 13",   input = "value",  min = 0, max = 127 },
        { name = "Knob 14",   input = "value",  min = 0, max = 127 },
        { name = "Knob 15",   input = "value",  min = 0, max = 127 },
        { name = "Knob 16",   input = "value",  min = 0, max = 127 },

        { name = "Pad 1",  input = "button", output = "value" },
        { name = "Pad 2",  input = "button", output = "value" },
        { name = "Pad 3",  input = "button", output = "value" },
        { name = "Pad 4",  input = "button", output = "value" },
        { name = "Pad 5",  input = "button", output = "value" },
        { name = "Pad 6",  input = "button", output = "value" },
        { name = "Pad 7",  input = "button", output = "value" },
        { name = "Pad 8",  input = "button", output = "value" },
        { name = "Pad 9",  input = "button", output = "value" },
        { name = "Pad 10", input = "button", output = "value" },
        { name = "Pad 11", input = "button", output = "value" },
        { name = "Pad 12", input = "button", output = "value" },
        { name = "Pad 13", input = "button", output = "value" },
        { name = "Pad 14", input = "button", output = "value" },
        { name = "Pad 15", input = "button", output = "value" },
        { name = "Pad 16", input = "button", output = "value" },

        { name = "Pad X", input = "value", min = 0, max = 127 },
        { name = "Pad Y", input = "value", min = 0, max = 127 },

        { name = "Macro X", input = "value", min = 0, max = 127 },
        { name = "Macro Y", input = "value", min = 0, max = 127 },

        { name = "FX X", input = "value", min = 0, max = 127 },
        { name = "FX Y", input = "value", min = 0, max = 127 },

        { name = "Combi X", input = "value", min = 0, max = 127 },
        { name = "Combi Y", input = "value", min = 0, max = 127 },

        { name = "Perf X", input = "value", min = 0, max = 127 },
        { name = "Perf Y", input = "value", min = 0, max = 127 },

        { name = "Pitch Bend",    input = "value",    min = 0, max = 16383 },
        { name = "Modulation",    input = "value",    min = 0, max = 127 },
        { name = "Aftertouch",    input = "value",    min = 0, max = 127 },
        { name = "Sustain Pedal", input = "value",    min = 0, max = 127 },
        { name = "Volume Pedal",  input = "value",    min = 0, max = 127 },
        { name = "Keyboard",      input = "keyboard" },
    }

    registerPadHitItems(items)
    remote.define_items(items)

    local inputs = {
        { pattern = "90 5B ?<???x>", name = "Back Button",    port = 3 },
        { pattern = "90 5C ?<???x>", name = "Forward Button", port = 3 },
        { pattern = "90 5D ?<???x>", name = "Stop Button",    port = 3 },
        { pattern = "90 5E ?<???x>", name = "Play Button",    port = 3 },
        { pattern = "90 5F ?<???x>", name = "Rec Button",     port = 3 },

        { pattern = "B? 03 ?<???x>", name = "Button 1" },
        { pattern = "B? 09 ?<???x>", name = "Button 2" },
        { pattern = "B? 0E ?<???x>", name = "Button 3" },
        { pattern = "B? 0F ?<???x>", name = "Button 4" },
        { pattern = "B? 10 ?<???x>", name = "Button 5" },
        { pattern = "B? 11 ?<???x>", name = "Button 6" },
        { pattern = "B? 12 ?<???x>", name = "Button 7" },
        { pattern = "B? 13 ?<???x>", name = "Button 8" },
        { pattern = "B? 14 ?<???x>", name = "Button 9" },
        { pattern = "B? 15 ?<???x>", name = "Button 10" },
        { pattern = "B? 16 ?<???x>", name = "Button 11" },
        { pattern = "B? 17 ?<???x>", name = "Button 12" },
        { pattern = "B? 18 ?<???x>", name = "Button 13" },
        { pattern = "B? 19 ?<???x>", name = "Button 14" },
        { pattern = "B? 1A ?<???x>", name = "Button 15" },
        { pattern = "B? 1B ?<???x>", name = "Button 16" },
        { pattern = "B? 1C ?<???x>", name = "Button 17" },
        { pattern = "B? 1D ?<???x>", name = "Button 18" },
        { pattern = "B? 1E ?<???x>", name = "Button 19" },
        { pattern = "B? 1F ?<???x>", name = "Button 20" },

        { pattern = "B? 3E xx", name = "Fader 1" },
        { pattern = "B? 3F xx", name = "Fader 2" },
        { pattern = "B? 4B xx", name = "Fader 3" },
        { pattern = "B? 4C xx", name = "Fader 4" },
        { pattern = "B? 4D xx", name = "Fader 5" },
        { pattern = "B? 4E xx", name = "Fader 6" },
        { pattern = "B? 4F xx", name = "Fader 7" },
        { pattern = "B? 50 xx", name = "Fader 8" },
        { pattern = "B? 51 xx", name = "Fader 9" },
        { pattern = "B? 52 xx", name = "Fader 10" },
        { pattern = "B? 53 xx", name = "Fader 11" },
        { pattern = "B? 55 xx", name = "Fader 12" },
        { pattern = "B? 56 xx", name = "Fader 13" },
        { pattern = "B? 57 xx", name = "Fader 14" },
        { pattern = "B? 59 xx", name = "Fader 15" },
        { pattern = "B? 5A xx", name = "Fader 16" },
        { pattern = "B? 66 xx", name = "Fader 17" },
        { pattern = "B? 67 xx", name = "Fader 18" },
        { pattern = "B? 68 xx", name = "Fader 19" },
        { pattern = "B? 69 xx", name = "Fader 20" },

        { pattern = "B? 23 xx", name = "Knob 1" },
        { pattern = "B? 29 xx", name = "Knob 2" },
        { pattern = "B? 2C xx", name = "Knob 3" },
        { pattern = "B? 2D xx", name = "Knob 4" },
        { pattern = "B? 2E xx", name = "Knob 5" },
        { pattern = "B? 2F xx", name = "Knob 6" },
        { pattern = "B? 34 xx", name = "Knob 7" },
        { pattern = "B? 35 xx", name = "Knob 8" },
        { pattern = "B? 36 xx", name = "Knob 9" },
        { pattern = "B? 37 xx", name = "Knob 10" },
        { pattern = "B? 38 xx", name = "Knob 11" },
        { pattern = "B? 39 xx", name = "Knob 12" },
        { pattern = "B? 3A xx", name = "Knob 13" },
        { pattern = "B? 3B xx", name = "Knob 14" },
        { pattern = "B? 3C xx", name = "Knob 15" },
        { pattern = "B? 3D xx", name = "Knob 16" },

        { pattern = "B? 6A xx", name = "Pad X" },
        { pattern = "B? 6B xx", name = "Pad Y" },

        { pattern = "E? xx yy",        name = "Pitch Bend",    value = "y*128 + x" },
        { pattern = "B? 01 xx",        name = "Modulation" },
        { pattern = "D? xx",           name = "Aftertouch" },
        { pattern = "B? 40 xx",        name = "Sustain Pedal" },
        { pattern = "B? 07 xx",        name = "Volume Pedal" },
        { pattern = "9? xx 00",        name = "Keyboard",      value = "0", note = "x", velocity = "64", port = 1 },
        { pattern = "<100x>? yy zz", name = "Keyboard",      port = 1 },
    }

    remote.define_auto_inputs(inputs)
    resolveControlIndexes(items)

    setMode(MODE_SYNTH)
    initLedButtons()
    initPadLeds()
end

-- Détection automatique des ports MIDI du Code 25 via requête d'identité SysEx (F0 7E 7F 06 01 F7)
function remote_probe(manufacturer, model, prober)
    local request_events = { remote.make_midi("F0 7E 7F 06 01 F7") }
    local response = "F0 7E 7F 06 02 00 01 05 31 04 ?? ?? ?? ?? F7"
    local results = {}

    local function match_events(mask, events)
        for _, event in ipairs(events) do
            if remote.match_midi(mask, event) ~= nil then
                return true
            end
        end
        return false
    end

    local responsePairs = {}
    for outPortIndex = 1, prober.out_ports do
        prober.midi_send_function(outPortIndex, request_events)
        prober.wait_function(50)
        for inPortIndex = 1, prober.in_ports do
            local events = prober.midi_receive_function(inPortIndex)
            if match_events(response, events) then
                responsePairs[outPortIndex] = inPortIndex
            end
        end
    end

    local ordered_keys = {}
    for k in pairs(responsePairs) do
        table.insert(ordered_keys, k)
    end
    table.sort(ordered_keys)

    local i = 1
    while i <= #ordered_keys do
        local outPort = ordered_keys[i]
        local inPort = responsePairs[outPort]
        local nextOutPort = ordered_keys[i + 1]
        if inPort ~= nil and nextOutPort ~= nil then
            local nextInPort = responsePairs[nextOutPort]
            if nextInPort ~= nil and inPort + 3 == nextInPort and outPort + 3 == nextOutPort then
                table.insert(results, {
                    in_ports = { inPort, inPort + 3, inPort + 2 },
                    out_ports = { outPort, outPort + 3, outPort + 2 },
                })
                i = i + 1
            end
        end
        i = i + 1
    end

    return results
end

-- Intercepte les CC 28..31 (changement de mode XY) et les CC 106..107 (axes Pad X / Pad Y) ;
-- retourne `false` pour laisser Reason traiter les autres entrées déclarées dans `inputs`.
function remote_process_midi(event)
    -- event[1] en 176..191 (0xB0..0xBF) correspond à un message Control Change sur n'importe quel canal
    if event[1] >= 176 and event[1] <= 191 and event[3] > 0 then
        for mode, cfg in pairs(XY_MODE_TARGETS) do
            if event[2] == cfg.cc then
                setMode(mode)
                return true
            end
        end
    end

    -- CC 106 = axe X du pad XY
    if event[2] == 106 then
        return handleXyAxis("x", event[3])
    end

    -- CC 107 = axe Y du pad XY
    if event[2] == 107 then
        return handleXyAxis("y", event[3])
    end

    return false
end

-- Écoule progressivement les messages SysEx LED en file uniquement sur LED_OUTPUT_PORT
-- en respectant la limite `max_bytes` allouée par Reason à chaque appel.
function remote_deliver_midi(max_bytes, port)
    if port ~= LED_OUTPUT_PORT or #pendingLedMessages == 0 then
        return {}
    end

    local out = {}
    while #pendingLedMessages > 0 and max_bytes >= 16 do
        table.insert(out, table.remove(pendingLedMessages, 1))
        max_bytes = max_bytes - 16
    end

    return out
end

-- Ouvre la session SysEx du Code 25 lorsque Reason active la surface de contrôle
function remote_prepare_for_use()
    return { remote.make_midi("F0 00 01 05 7F 31 04 6D 00 01 01 F7") }
end

-- Ferme proprement la session SysEx lorsque la surface est désactivée ou Reason quitté
function remote_release_from_use()
    return { remote.make_midi("F0 00 01 05 7F 31 04 6D 00 01 00 F7") }
end

-- Réagit aux changements d'état remontés par Reason (boutons LED 1..16 et pads Kong / Redrum)
function remote_set_state(changed_items)
    if type(changed_items) ~= "table" then
        return
    end

    for _, entry in ipairs(changed_items) do
        local idx = nil
        if type(entry) == "number" then
            idx = entry
        elseif type(entry) == "table" then
            idx = entry.item or entry.item_index or entry.index
        end

        if idx ~= nil then
            local btn = findLedButtonByIndex(idx)
            if btn ~= nil then
                queueButtonLedState(btn, readButtonIsOn(btn))
            end

            local pad = PAD_HIT_ITEMS[idx]
            if pad ~= nil then
                applyPadLedState(pad, idx)
            end
        end
    end
end
