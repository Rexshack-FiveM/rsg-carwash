-- From the game's own scripts am_mp_sb_car_wash.c and fm_content_car_wash_detailing.c (Money Fronts), except where it says estimate.
Places = {
    door = vector3(26.39, -1409.89, 28.33),            -- the office door of Hands On Car Wash
    outside = vector4(26.29, -1410.76, 28.34, 179.5),  -- where somebody who comes out stands
    man = vector4(29.30, -1412.60, 28.37, 180.0),      -- the man who talks about money (estimate, on the pavement in front of the office)
    manModel = 's_m_m_autoshop_01',
    bay = vector4(7.07, -1405.67, 28.27, 88.85),       -- where cars are washed by hand
}
-- The office. It comes with the game; rsg-ipl loads it (its module money_fronts).
Room = {
    centre = vector3(26.07, -1398.98, -75.0),
    exit = vector3(26.92, -1402.60, -75.0), entry = 355.0, -- the way in and out
    desk = vector3(23.72, -1397.58, -74.4),            -- the laptop
    money = vector3(27.29, -1398.51, -74.1),           -- the bags with money that is being washed
}
-- Where customers live: the car stands here, and goes back here.
Customers = {
    vector4(-575.70, 408.89, 99.55, 4.9), vector4(-980.85, 783.73, 172.75, 40.0), vector4(-1964.82, 270.51, 85.43, 275.8), vector4(-70.46, 497.60, 143.34, 328.9),
    vector4(-1821.68, -621.59, 10.04, 316.9), vector4(-1328.94, -1110.07, 5.98, 18.3), vector4(-587.30, 748.89, 182.82, 213.0), vector4(-1352.06, 605.73, 132.86, 102.5),
    vector4(-1063.81, -1038.06, 1.07, 290.5), vector4(-1192.16, -1371.37, 3.54, 24.5), vector4(-1783.00, -655.85, 9.40, 322.1), vector4(941.37, -505.65, 58.98, 29.3),
    vector4(-1521.23, -201.57, 52.91, 125.6), vector4(-3025.90, 546.32, 6.45, 267.7), vector4(-384.31, 26.79, 46.55, 86.4), vector4(1389.36, -1734.19, 64.59, 291.6),
    vector4(885.90, -588.33, 56.36, 329.1), vector4(-1112.96, 474.63, 81.15, 167.8), vector4(319.01, 563.55, 153.54, 304.8), vector4(1282.12, -651.98, 66.56, 290.6),
}
