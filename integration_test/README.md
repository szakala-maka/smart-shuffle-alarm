# Device acceptance tests

Native scheduling and ring tests must use an explicitly selected emulator serial.
See `docs/ANDROID.md`; never reboot an emulator in use by another project.
Host integration tests will be added with the application service. A simulator
build alone does not verify physical ringing, silent/Focus behavior or reboot.
