Config = {}

Config.Debug = false
Config.MinPlayers = 2
Config.MaxPlayers = 12
Config.DefaultLaps = 2
Config.CountdownSeconds = 10
Config.CheckpointRadius = 16.0
Config.MarkerDrawDistance = 120.0

Config.Commands = {
    Host = 'racehost',
    List = 'races',
    Join = 'racejoin',
    Start = 'racestart',
    Leave = 'raceleave'
}

Config.Tracks = {
    {
        id = 1,
        name = 'City Sprint',
        laps = 2,
        checkpoints = {
            vec3(-518.45, -258.17, 35.61),
            vec3(-831.36, -102.47, 36.72),
            vec3(-1023.18, -344.25, 37.79),
            vec3(-1154.42, -657.37, 22.88),
            vec3(-1295.85, -975.07, 11.93),
            vec3(-1015.44, -1205.68, 5.83),
            vec3(-707.52, -1114.13, 10.97),
            vec3(-466.25, -788.47, 30.51)
        }
    },
    {
        id = 2,
        name = 'Docks Dash',
        laps = 3,
        checkpoints = {
            vec3(1062.28, -2367.11, 30.44),
            vec3(925.35, -2458.34, 28.48),
            vec3(786.73, -2428.14, 20.19),
            vec3(805.34, -2189.41, 28.63),
            vec3(966.75, -2118.23, 31.31),
            vec3(1153.14, -2125.76, 47.83),
            vec3(1144.52, -2362.17, 30.76),
            vec3(1078.44, -2492.11, 28.55)
        }
    }
}
