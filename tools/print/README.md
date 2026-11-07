# Porsche-print als Model Target

`porsche_print.obj` is de vorm van de geprinte Porsche 911 (214 × 62 × 89 mm), teruggerekend uit de gcode
(de originele STL's waren niet meer beschikbaar). Eenheid: **meter**, Y omhoog, voorkant naar +Z,
oorsprong = midden van de auto op de grond. Carrosserie + 4 banden, bodem dicht (zoals met bodemplaat).

Opnieuw genereren:
```
python gcode2pts.py 1_carrosserie.gcode body_pts.npy 0.3
python pts2mesh.py body_pts.npy out
python build_car.py out porsche_print.obj
```
Wielmaten (Ø31 mm, 15 mm breed) en asposities (wielbasis 119.5 mm, as 7.4 mm boven de onderrand)
komen uit `3_wielen_4x.gcode` en de as-gaten in de carrosserie.
