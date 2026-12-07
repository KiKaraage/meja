# Walkthrough

How the DEsk desktop looks in Meja. Every frame is made from the
`meja:test` image by `scripts/meja-walkthrough capture`, with one of two
producers: `desk-preview`, which renders the desk assets with no
compositor, or a short live `desk --headless` session captured with
`grim`. No seat, keyboard, or GPU is needed. Rebuild the frames with
`scripts/meja-walkthrough build`. The list of features lives in
`docs/walkthrough.tsv`. Run `scripts/meja-walkthrough freshness` to check
that the frames on disk match the pinned image and capture inputs.

## Proven in the Meja image

The frames below are captured from the pinned image. Each one is listed in
`docs/walkthrough.tsv` with the producer that made it. The manifest records
the frame hashes, the image ID, and the capture input hash of the capture run.


## Desk

### The desk

A walnut desk at first light. The Control Panel plate is at the back left, the clock is in the middle, and the red post box is at the back right. ALL APPS is at the top right. The first start note sits on the desk.

![The desk](walkthrough/desk.png)

### The clock

An LED clock in a black bezel with the day, the media keys, and the PC key. It tells the time and the battery.

![The clock](walkthrough/clock.png)

## Calendar

### The calendar

Month, year, week, and day pages from a ring-bound desk calendar, with the day tabs at the right edge.

![The calendar](walkthrough/calendar.png)

### Plans

A day page with plans, sticky notes in six colours, and a to-do list. The settings drew the demo events.

![Plans](walkthrough/agenda.png)

## Notebook

### The memo pad

A ring-bound memo pad with handwriting and a Japanese candidate window from the built-in input method.

![The memo pad](walkthrough/memo.png)

## Post box

### The post box

Notifications in a red post box. Each is a card with the app name and the text.

![The post box](walkthrough/post.png)

## Bookshelf

### The bookshelf

Apps filed in binders by category. The memo pad, the calendar, the clock, and the post box sit below.

![The bookshelf](walkthrough/shelf.png)

## All apps

### The All Apps book

Every program on the machine, A to Z, with a search field, an A to Z thumb index, and the category under each name. The live book counts the installed programs.

![The All Apps book](walkthrough/book.png)

## Control Panel

### The Control Panel

CPU and memory meters, the battery gauge, the volume dial, the lamp and screen sliders, the wireless and Bluetooth switches, and the Lock, Sleep, Night, and Display buttons.

![The Control Panel](walkthrough/console.png)

## Settings

### Shell Settings

The paper settings book. The Windows page has the paper, the close toss, and the corner lift, with the subject tabs outside the page.

![Shell Settings](walkthrough/settings.png)

## Apps

### The calculator

A fold-up calculator on the desk, with a notepad on the lid and the function keys below. It opens from the drawer.

![The calculator](walkthrough/calculator.png)

### Notebook

One notebook to type in, with the pen and the marker in the tray and the page number at the top.

![Notebook](walkthrough/notepad.png)

### The Experience Index

Five brass gauges rate the processor, memory, graphics, 3D graphics, and disk. The base score is the lowest of the five.

![The Experience Index](walkthrough/index.png)

## Lock

### The lock screen

The door from the corridor, with the password slot and the time. The desk stays behind the door.

![The lock screen](walkthrough/lock.png)

## Room

### The room at first light

The room draws from black to full light. The bookcase, the console, and the post box stand on the desk.

![The room at first light](walkthrough/boot.png)

## Login

### The gtkgreet login screen

Meja's login screen under cage. The username field, the desk-session selector, and the Log in button. The capture is from the spare-disk boot, build/logs/greeter-e2e.png. It is kept by hand.

![The gtkgreet login screen](walkthrough/greeter.png)

## Windows

### X11 apps

A window from an X11 program on DEsk paper. DEsk starts Xwayland when the first X11 program opens.

![X11 apps](walkthrough/x11.png)

## Not captured

The entries below are part of the product but have no frame here. They
need a human display, a real keyboard, or a GL or DRM host. The walkthrough
does not fake these.


### The drawer

Not captured. DEsk reads the pointer on the brass handle. The walkthrough makes no drawer frame.

### The on-screen keyboard

Not captured. There is no virtual keyboard frame in the Meja image yet.

### Screen sharing

Not captured. ScreenCast needs linux-dmabuf from a GL or DRM host. The pixman result is a known limit.
