JobList = {}

-- Delivery Jobs Configuration
-- `location` vector4: x,y,z = completion checkpoint; w = heading required to complete (alignment).
-- `headingOffset` and deliveryForward/Right/Z offsets affect the drawn marker only, not completion.
JobList.Deliveries = {
    -- Building Material Deliveries
    {
        id = 1,
        name = 'Construction Site - Sandy Shores',
        location = vector4(1725.40, 3662.81, 34.96, 204.96), -- x, y, z, heading for trailer
        headingOffset = 180.0,
        cargoType = 'building',
        category = 'Building Materials',
        description = 'Deliver construction materials to Sandy Shores building site'
    },
    {
        id = 2,
        name = 'Lumber Yard - Paleto Bay',
        location = vector4(-784.76, 5401.35, 34.15, 91.10),
        headingOffset = 0.0,
        cargoType = 'building',
        category = 'Building Materials',
        description = 'Deliver lumber to Paleto Bay lumber yard'
    },

    -- Food Deliveries
    {
        id = 3,
        name = '24/7 Supermarket - Harmony',
        location = vector4(1172.86, 2726.43, 38.07, 271.40),
        headingOffset = 0.0,
        cargoType = 'food',
        category = 'Food Supply',
        description = 'Deliver food supplies to Harmony 24/7'
    },
    {
        id = 4,
        name = 'Restaurant District - Los Santos',
        location = vector4(-1173.01, -892.68, 13.67, 29.09),
        headingOffset = 120.0,
        cargoType = 'food',
        category = 'Food Supply',
        description = 'Deliver fresh food to Los Santos restaurant district'
    },
    {
        id = 5,
        name = 'Cluckin Bell - Paleto',
        location = vector4(-124.98, 6348.37, 31.58, 135.43),
        headingOffset = 270.0,
        cargoType = 'food',
        category = 'Food Supply',
        description = 'Deliver supplies to Cluckin Bell in Paleto Bay'
    },

    -- Fragile Deliveries
    {
        id = 6,
        name = 'Electronics Store - Sandy Shores',
        location = vector4(1689.67, 3748.98, 33.92, 225.94),
        headingOffset = 90.0,
        cargoType = 'fragile',
        category = 'Fragile Goods',
        description = 'Deliver fragile electronics (Handle with care!)'
    },
    {
        id = 7,
        name = 'Medical Facility - Grapeseed',
        location = vector4(1809.83, 4698.56, 40.10, 88.10),
        headingOffset = 5.0,
        cargoType = 'fragile',
        category = 'Fragile Goods',
        description = 'Deliver medical equipment to Grapeseed clinic'
    },

    -- General Cargo
    {
        id = 8,
        name = 'Warehouse - Sandy Shores Airfield',
        location = vector4(1736.50, 3285.62, 41.18, 285.53),
        headingOffset = 329.0,
        cargoType = 'general',
        category = 'General Cargo',
        description = 'Deliver general goods to Sandy Shores airfield warehouse'
    },
    {
        id = 9,
        name = 'Storage Depot - Grapeseed',
        location = vector4(2547.67, 4658.46, 33.64, 21.30),
        headingOffset = 137.0,
        cargoType = 'general',
        category = 'General Cargo',
        description = 'Deliver mixed cargo to Grapeseed storage depot'
    },

    -- Fuel Deliveries
    {
        id = 10,
        name = 'Gas Station - Harmony',
        location = vector4(1215.36, 2661.11, 37.46, 5.05),
        headingOffset = 170.0,
        cargoType = 'fuel',
        category = 'Fuel Transport',
        description = 'Deliver fuel to Harmony gas station'
    },
    {
        id = 11,
        name = 'Fuel Depot - Sandy Shores',
        location = vector4(1779.00, 3328.49, 41.07, 28.84),
        headingOffset = 122.0,
        cargoType = 'fuel',
        category = 'Fuel Transport',
        description = 'Deliver fuel to Sandy Shores depot'
    },

    -- Vehicle Transport
    {
        id = 12,
        name = 'Car Dealership - Paleto Bay',
        location = vector4(-223.46, 6204.10, 31.20, 136.99),
        headingOffset = 266.0,
        completionDistance = 6.0,
        cargoType = 'vehicles',
        category = 'Vehicle Transport',
        description = 'Deliver vehicles to Paleto Bay dealership'
    },
    {
        id = 13,
        name = 'Auto Shop - Sandy Shores',
        location = vector4(1178.31, 2674.86, 37.62, 267.23),
        headingOffset = 4.0,
        cargoType = 'vehicles',
        category = 'Vehicle Transport',
        description = 'Deliver vehicles to Sandy Shores auto shop'
    },

    -- Long Distance High Pay
    {
        id = 14,
        name = 'Port - Los Santos',
        location = vector4(1171.61, -2968.04, 5.95, 270.13),
        headingOffset = 0.0,
        cargoType = 'general',
        category = 'General Cargo',
        description = 'Long haul delivery to Los Santos shipping port'
    },
    {
        id = 15,
        name = 'Industrial Zone - Los Santos',
        location = vector4(950.50, -1498.97, 30.70, 273.51),
        headingOffset = 356.0,
        cargoType = 'building',
        category = 'Building Materials',
        description = 'Long haul construction materials to LS industrial zone'
    }
}

-- You can add more deliveries by copying the format above
-- Make sure each job has a unique ID