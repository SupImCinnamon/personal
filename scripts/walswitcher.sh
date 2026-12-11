#! /bin/bash

wallpaperFolder="/home/cinnamon/Pictures/Wallpapers"

#echo "$wallpaperFolder/test.png"

wallpapers=(
    "$wallpaperFolder/a_man_and_dog_riding_bikes_in_a_field_with_a_house_in_the_background.jpg"
    "$wallpaperFolder/a_cartoon_of_a_woman_in_a_pool.jpg"
    "$wallpaperFolder/a_cartoon_of_a_girl_standing_on_a_balcony_with_red_balloons.jpeg"
    "$wallpaperFolder/a_cartoon_of_a_girl_with_long_pink_hair_sitting_on_a_balcony.png"
    "$wallpaperFolder/a_group_of_people_sitting_on_a_rock_by_a_body_of_water.jpg"
    "$wallpaperFolder/a_girl_with_short_brown_hair_and_white_shirt.jpg"
    "$wallpaperFolder/a_city_with_towers_and_towers.jpg"
    "$wallpaperFolder/a_cat_standing_in_front_of_a_building.jpg"
    "$wallpaperFolder/a_cartoon_of_a_woman_standing_on_a_railing_overlooking_a_body_of_water.jpg"
    "$wallpaperFolder/a_beach_with_palm_trees_and_a_moon.png"
    "$wallpaperFolder/a_road_leading_to_a_city.jpg"
    "$wallpaperFolder/a_person_standing_on_a_street_at_night.png"
    "$wallpaperFolder/a_moon_and_clouds_at_night.jpg"
    "$wallpaperFolder/a_cartoon_of_a_woman_lying_on_a_pile_of_books.png"
    "$wallpaperFolder/a_bench_next_to_a_river.jpg"
    "$wallpaperFolder/a_man_and_woman_posing_for_a_picture.jpg"
)

# a_girl_standing_in_front_of_a_guitar_case.jpg
# a_gas_station_at_night.jpg

length=${#wallpapers[*]}

INTERVAL=15
prevRandom=0

while [ true ]; do
    randomWallpaper=$(( RANDOM % ($length)))
    while [ $prevRandom -eq $randomWallpaper ] ; do
        randomWallpaper=$(( RANDOM % ($length)))
    done
    prevRandom=$randomWallpaper

    caelestia wallpaper -f ${wallpapers[$randomWallpaper]}
    caelestia scheme set -n dynamic
    caelestia scheme set -v vibrant
    

    notify-send "Wallpaper Switcher" "Switched Wallpaper"
    sleep $((INTERVAL * 60))
done
