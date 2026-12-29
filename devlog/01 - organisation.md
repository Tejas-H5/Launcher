# Organisation

I create a LOT of projects, and I need a way to quickly switch between them. 
It's just a matter of putting a terminal there. 
So far, I've got a decent file explorer that can navigate my D: drive (cant switch volumes I dont think, might need to implement that later).
It sorts the folders based on how recently I entered that folder before. 
This is very nice!
It was a bit of a pain to get it all set up, which is probably why I might have missed the forest for the trees a bit. 
We can also press 'T' to launch a terminal in the current folder (hardcoded to alacritty). 
This is all!

This thing sounds like a waste of time, but I'm convinced that before AI, people were similarly productive.
It was just harder to get to that state of mind, but still doable. 
That is kinda where I want to be.

I have since stopped using this because I figure I can just write the `cd` command in my journal entry for the project,
and paste it into the two terminals as needed. 
I no longer thing that is good enough due to the large volume of stuff I plan on working on.
The OS should already have provided a nice way to quickly navigate files and folders, and open things in them, but it doesnt sadly.

## Changes

I'm thinking to implement something like this:

projects screen (...)
    -> List of projects, sort them by how recently we did something here
    -> Press "A" to add more projects, or select 'add more projects' UI entry

from projects screen -> file picker
    What we have now.

How hard could it be?

## Changes 2

However. What do we do once we've picked a project? Go back to the file picker? 
It's as if rather than one view invoking the other, what we really want is two views side by side
that we can switch between as needed.
I'll make that instead.
