# Store the elevation gain of a hike

`Hike` stores `elevationGain` next to its `track`, although the track determines it. The log list shows the gain of every hike, and a long hike has about 30,000 track points. With the gain computed on each read, the list dropped to 20 frames per second on an iPhone 13. `track` is a `let`, so the stored value cannot go out of date.
