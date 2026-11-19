# Built-in keyboard stops working

Symptom: the laptop keyboard stops responding while an external keyboard
still works. Type the commands below on the external keyboard.

On frieda the built-in keyboard is `AT Translated Set 2 keyboard`, driven by
`atkbd` on port `serio0` of the i8042 (PS/2) controller. The TrackPoint /
touchpad sits on the same controller, on `serio1`.

## Quick fix

Re-attach the keyboard to its driver, no reboot needed:

```sh
echo -n serio0 | sudo tee /sys/bus/serio/drivers/atkbd/unbind
echo -n serio0 | sudo tee /sys/bus/serio/drivers/atkbd/bind
```

sway picks the re-created device up by itself. This fixed it on 2026-11-19.

If it does not help, in order of effort:

1. Press and release Ctrl, Alt, Shift and Super once on each keyboard (a
   modifier sway believes is held makes every key look dead).
2. `systemctl suspend`, wake with the power button (resume resets the
   controller).
3. Reboot.

## Diagnose (before the quick fix, if you have a minute)

Work outward from the hardware; the first layer where key presses vanish is
the culprit.

1. Hardware / firmware: does the keyboard work on a text console
   (Ctrl+Alt+F2) or in the firmware setup (F1 at boot)? If yes, the hardware
   is fine.

2. Interrupts: do key presses still reach the CPU?

   ```sh
   grep i8042 /proc/interrupts     # run, press laptop keys, run again
   ```

   The first i8042 line (IRQ 1, keyboard) should count up. If it does not,
   the controller or keyboard sends nothing.

3. Kernel input events:

   ```sh
   nix shell nixpkgs#evtest -c sudo evtest    # pick "AT Translated Set 2 keyboard"
   ```

   Interrupts count up but no events: `atkbd` is out of sync (the quick fix
   resets it). Events appear: the kernel is fine, look at sway (4).

4. sway:

   ```sh
   swaymsg -t get_inputs | jq '.[] | select(.identifier=="1:1:AT_Translated_Set_2_keyboard") | .libinput.send_events'
   ```

   Must be `enabled`; otherwise
   `swaymsg input 1:1:AT_Translated_Set_2_keyboard events enabled`.

5. Kernel log, for controller errors (timeouts, "lost synchronization",
   resets):

   ```sh
   journalctl -k -b | grep -iE "i8042|atkbd|serio|psmouse"
   ```

Also note when it happened and what preceded it: resume from suspend, lid
closed/opened, docking, plugging in a USB keyboard or mouse. A pattern
narrows the cause.

## Possible causes

- The `atkbd` driver lost track of the keyboard's state without logging
  anything. Re-binding re-initialises the keyboard, which is why the quick
  fix works. On 2026-11-19 there was no suspend and no kernel error; the
  only nearby event was the USB TrackPoint Keyboard II reconnecting.
- The i8042 controller is shared with the TrackPoint/touchpad on `serio1`.
  On frieda the kernel misdetects that device as a "PS/2 Logitech Mouse"
  (`psmouse serio1: logips2pp: Detected unknown Logitech mouse model 4`);
  a confused mouse protocol can disturb the keyboard on the same controller.

## Permanent fixes, if it keeps happening

Try one at a time in `nixos/hosts/frieda.nix`, `just config`, reboot, and
watch whether it recurs:

```nix
boot.kernelParams = [ "i8042.reset" ];       # reset the controller at boot/resume
boot.kernelParams = [ "i8042.nomux" ];       # no multiplexed AUX ports
boot.kernelParams = [ "psmouse.proto=bare" ]; # plain PS/2 protocol for serio1
```

`psmouse.proto=bare` costs TrackPoint/touchpad extras (scrolling, gestures
may change), so check those afterwards.
