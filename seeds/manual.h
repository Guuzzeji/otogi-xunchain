/* Scanned, never compiled: tools.recomp --exclude-manual ../seeds/manual.h.
 * "void sub_X(void) {" = replaced by src/*.zig; the lifter leaves the body out.
 * "extern void sub_X_gen(void);" = wrapped: the lifter emits the body as sub_X_gen
 * and src/*.zig defines sub_X around it. Keep in sync with the Zig exports. */

/* src/manual.zig: boot */
void sub_000E571D(void) {}  /* XAPI DVD media check */
void sub_000FA2A0(void) {}  /* D3D_BlockOnTime */
extern void sub_000FA0C0_gen(void);  /* D3D pushbuffer kick: no PFB flush wait */
extern void sub_000C81A0_gen(void);  /* game: XMV movie step (RECOMP_NO_MOVIE skips) */
extern void sub_001466A8_gen(void);  /* XMVDecoder_GetNextFrame: moves a test's clock while it waits */
extern void sub_000E983E_gen(void);  /* D3DXMatrixPerspectiveFovLH: widescreen aspect, fov */
extern void sub_000167B0_gen(void);  /* game: sphere-in-frustum test, counted per call site */
extern void sub_00016A80_gen(void);  /* game: cull planes of the stage camera: widescreen ratio, fov */
extern void sub_00044060_gen(void);  /* game: pad read; camera speed and mouse on the right stick */
extern void sub_000E2BB0_gen(void);  /* XAPI Sleep: the sound thread keeps step with a test's ticks */
extern void sub_00072E60_gen(void);  /* game: is the sound thread done? polled in a loop (0x78037) */
extern void sub_00072A50_gen(void);  /* game: stop a stream and spin until the sound thread has */
extern void sub_000728C0_gen(void);  /* game: is a stream's voice still playing? polled in a loop (0x731DA) */
extern void sub_0006EDF0_gen(void);  /* game: does a sound effect still play? polled in 0x6EEA0, 0x6EEF0, 0x6EF50 */
extern void sub_0002FB90_gen(void);  /* game: read the pads; polled in a loop (0xC87DA) until the button is let go */
extern void sub_0012D13B_gen(void);  /* DirectSound: is a voice off the chip yet? polled in a loop (0x12DC1F) */

/* src/logic_rate.zig: what ignores the game's step length (logic_fps); it says what each is */
extern void sub_00011330_gen(void);
extern void sub_00018480_gen(void);
extern void sub_00018710_gen(void);
extern void sub_0001B8B0_gen(void);
extern void sub_0001D8F0_gen(void);
extern void sub_0001E920_gen(void);
extern void sub_0001EDB0_gen(void);
extern void sub_00021750_gen(void);
extern void sub_00024340_gen(void);
extern void sub_00026BF0_gen(void);
extern void sub_00028000_gen(void);
extern void sub_0002A5B0_gen(void);
extern void sub_00035470_gen(void);
extern void sub_00037070_gen(void);
extern void sub_00042DE0_gen(void);
extern void sub_00045ED0_gen(void);
extern void sub_000463F0_gen(void);
extern void sub_000479A0_gen(void);
extern void sub_00047FE0_gen(void);
extern void sub_0004C5A0_gen(void);
extern void sub_0004D150_gen(void);
extern void sub_0004D330_gen(void);
extern void sub_0004FFF0_gen(void);
extern void sub_00052560_gen(void);
extern void sub_0005A240_gen(void);
extern void sub_0005A310_gen(void);
extern void sub_0005A450_gen(void);
extern void sub_0005D300_gen(void);
extern void sub_0005DAD0_gen(void);
extern void sub_000612A0_gen(void);
extern void sub_00061550_gen(void);
extern void sub_00063230_gen(void);
extern void sub_00064DD0_gen(void);
extern void sub_00065170_gen(void);
extern void sub_000684A0_gen(void);
extern void sub_00068520_gen(void);
extern void sub_00068620_gen(void);
extern void sub_00068660_gen(void);
extern void sub_00068910_gen(void);
extern void sub_0006CAC0_gen(void);
extern void sub_0007C5D0_gen(void);
extern void sub_00081100_gen(void);
extern void sub_00086360_gen(void);
extern void sub_00086400_gen(void);
extern void sub_0008A0B0_gen(void);
extern void sub_0008C730_gen(void);
extern void sub_0008E710_gen(void);
extern void sub_00092D90_gen(void);
extern void sub_00096180_gen(void);
extern void sub_000D5370_gen(void);
extern void sub_000DB930_gen(void);

/* src/manual.zig: XAPI input */
void sub_0016E924(void) {}  /* XInitDevices */
void sub_0016E929(void) {}  /* XGetDevices */
void sub_0016E94B(void) {}  /* XGetDeviceChanges */
void sub_0016EA1A(void) {}  /* XInputOpen */
void sub_0016EA70(void) {}  /* XInputClose */
void sub_0016EA7C(void) {}  /* XInputGetCapabilities */
void sub_0016EC54(void) {}  /* XInputGetState */
void sub_0016ECC7(void) {}  /* XInputSetState */

/* src/gl_hle.zig: D3D8 (XDK 5455, names from XbSymbolDatabase) */
extern void sub_000F4D00_gen(void);  /* D3DDevice_Swap */
extern void sub_000F4EB0_gen(void);  /* D3DDevice_Clear */
extern void sub_000F8330_gen(void);  /* D3DDevice_SetViewport */
extern void sub_000F78D0_gen(void);  /* D3DDevice_SetTransform */
extern void sub_000F8590_gen(void);  /* D3DDevice_SetTexture */
extern void sub_000F7130_gen(void);  /* D3DDevice_SetStreamSource */
extern void sub_000F8740_gen(void);  /* D3DDevice_SetIndices */
extern void sub_000F7530_gen(void);  /* D3DDevice_SetVertexShader */
extern void sub_000F95E0_gen(void);  /* D3DDevice_SetPixelShader */
extern void sub_000F6EC0_gen(void);  /* D3DDevice_CreateVertexShader */
extern void sub_000F7020_gen(void);  /* D3DDevice_SetVertexShaderConstant1 (fastcall) */
extern void sub_000F7080_gen(void);  /* D3DDevice_SetVertexShaderConstant4 (fastcall) */
extern void sub_000FA090_gen(void);  /* D3DDevice_BeginPush */
extern void sub_000FA0B0_gen(void);  /* D3DDevice_EndPush */
void sub_000F90F0(void) {}           /* D3DDevice_DrawVertices: replaced */
void sub_000F9190(void) {}           /* D3DDevice_DrawIndexedVertices: replaced */
void sub_000F8F80(void) {}           /* D3DDevice_DrawVerticesUP: replaced */
extern void sub_000F7CF0_gen(void);  /* D3DDevice_SetRenderTarget */
extern void sub_000F7FC0_gen(void);  /* D3DDevice_CopyRects */
extern void sub_000FE580_gen(void);  /* Lock2DSurface */
extern void sub_000F9570_gen(void);  /* D3DDevice_CreatePixelShader */
extern void sub_000FA990_gen(void);  /* D3DDevice_BeginPushBuffer */
extern void sub_000FAA00_gen(void);  /* D3DDevice_EndPushBuffer */
extern void sub_000FA6F0_gen(void);  /* D3DDevice_RunPushBuffer */
