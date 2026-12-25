# Additions to the installer zip (TARGET_RELEASETOOLS_EXTENSIONS)


def FullOTA_Assertions(info):
    """Stop before anything is written if Android could not start or its data would be damaged."""
    # The first TWRP for this phone knows nothing about file encryption. It writes into the encrypted folders, and its
    # factory reset never ends because the encrypted names can contain slashes.
    info.script.AppendExtra(
        'getprop("ro.echo.recovery") == "2" ||\n'
        '    abort("This version encrypts your data and needs TWRP 3.7.0-2 for the ECHO Moon.'
        ' Install that first, then start it and install this zip again.");')
    # Data from before the encryption
    info.script.AppendExtra(
        'run_program("/sbin/sh", "-c", "[ ! -d /data/system -o -e /data/unencrypted/key ]") == "0" ||\n'
        '    abort("The data on this phone is not encrypted, but this version needs that.'
        ' In TWRP: Wipe > Format Data (this erases everything), then install again.");')
