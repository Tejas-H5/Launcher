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

## Change 1 (at least, the ones I'm writing about from now on)

I'm thinking to implement something like this:

projects screen (...)
    -> List of projects, sort them by how recently we did something here
    -> Press "A" to add more projects, or select 'add more projects' UI entry

from projects screen -> file picker
    What we have now.

How hard could it be?

## Change 2

However. What do we do once we've picked a project? Go back to the file picker? 
It's as if rather than one view invoking the other, what we really want is two views side by side
that we can switch between as needed.
I'll make that instead.

## Change 3

Took all day actually. If I could focus more, might have done it sooner maybe?
Anyway. It seems decent. `cbor` broke because I was giving it a pointer and it didn't like that for some reason,
    possibly due to gingerbill's recent update to odin: https://github.com/odin-lang/Odin/pull/8489
    He also has a youtube video about it, which is where I first heard about it.

Still a couple lifetime issues and memory management issues. 
Will think about how to fix that and make it more concrete.
The UI is also appears rigid, but it's actually surprisingly flexible.
At no point have I thought 'noo the frameworkd doesnt have this thing' yet, but I haven't really aimed that high yet.

We still need a way to move from the D:\ volume to other volumes, for completeness.
I'm thinking it doesn't need any new UI.
Just it needs to allow me to select between
```
C:\
D:\
```
Ez.

## Change 4

We still havent implemented the volumes yet, but supposedly we can bind to a `GetLogicalDrives` windows method and call that.
Also, I want to be able to search views by typing. 
So if I know what I'm after, I should be able to filter down the items by some text. 
We could either:
- Track list position by name, and then whenever we want to move, we
    - get the current index
    - move the index
    - set the current item to a name
- Or, we can keep tracking by index
    - Before filtering a list, we store which thing we are on
    - mutate the list
    - update the index
Second approach seems easier.

## Change 5

Some more thinking - it isn't clear when I press p to toggle project whether we're opening it in the current folder, or the selected folder.
These are different. 
Intuitively, as a user, I'd expect it to happen on the selection. 
That is, unless I am inside my project, in which case I expect it to happen on the project. 
From a programmer POV I want it to be the current folder, or the selected folder, not both. 
We can write an alternate view where the 'preview' of a folder is simply the file contents of that folder.
In a sense, we have a 'folder' viewer that filters out files, and then a preview that shows all folders/files inside a folder.
If this were the UI, the user intuition would become the selected folder.
This is quite nice actually - the project view can also preview projects and launch terminals in them, for example.
The one possibly unintuitive thing is that searching will narrow projects, not files in the preview. 
We'll cross that bridge when we get to it


# Main Missions: 

- [x] Volumes
- [x] Finding for files
    - [x] Finding for projects
- [x] Preview pane
    - [x] Project toggle to work on the selection, not the current view folder, same with launching terminals and other such commands
    - [x] Launch terminals within any view
- [x] Some UI fixup
    - [x] Error can't be seen clearly anymore
    - [x] [P]roject[Enter] <- this gotta be fixed
    - [x] When finding, I can't toggle project easily. Need a way to escape finding and maintain selection, 
        maybe enter to close the finder and keep my selection.
    - [x] Entering a folder to clear finder
- [x] Fix the memory corruption issues that occasionally happen when navigating

# Side missions:

- [x] Make the status bar visible on all screens or remove it
    - [x] `m := im.rect().y0` This is how we do UI layout right now, we should think of a better way
        - For now just hardcoding it. But we could move the split into the framework.
            Eventually I'll have a proper UI tree so I wont bother spending too much time on this

- [x] Figure out if the projects view should be sorted by recency or not. Maybe not.
- [ ] Clean up the dirty flags
- [ ] Figure out a better way to layout rectangles in general
