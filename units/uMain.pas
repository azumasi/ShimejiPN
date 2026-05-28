{$mode objfpc}{$H+}
unit uMain;

// TAppController: top-level application controller.
// Initialises all subsystems, creates the first mascot, starts the tick loop.
// Mirrors Java Main.java.

interface

uses
  Classes, SysUtils, Forms, Dialogs, fgl,
  uTypes, uSettings, uManager, uMascot, uMascotWindow,
  uImagePair, uConfiguration, uBehavior, uPlatformFactory;

type
  TConfigMap = specialize TFPGMap<string, TConfiguration>;

  TAppController = class
  private
    FSettings:   TSettings;    // owned
    FManager:    TManagerImpl; // owned
    // Map of ImageSet → TConfiguration (one per image set in use).
    FConfigs:    TConfigMap; // owned
    FLockFile:   Integer; // file handle for Mac lock file, -1 if not used
    FRunning:    Boolean;

    // Acquire the single-instance lock (Mac: lock file, Win: CreateMutex).
    // Returns True if we're the only instance.
    function AcquireLock: Boolean;
    procedure ReleaseLock;

    // Load or return cached TConfiguration for the given image set.
    function GetOrLoadConfig(const AImageSet: string): TConfiguration;

    // Create a mascot with the given image set and start it.
    procedure SpawnMascot(const AImageSet: string);

  public
    constructor Create;
    destructor Destroy; override;

    // Application entry point.
    procedure Run;
    // Call before Application.Terminate.
    procedure Shutdown;
  end;

var
  AppController: TAppController = nil;

implementation

uses
  LCLType,
  uMascotBase;

// ---------------------------------------------------------------------------
// Constructor / Destructor
// ---------------------------------------------------------------------------

constructor TAppController.Create;
begin
  inherited Create;
  FSettings  := TSettings.Create(SETTINGS_JSON);
  FManager   := TManagerImpl.Create;
  FConfigs   := nil; // created in Run
  FLockFile  := -1;
  FRunning   := False;
end;

destructor TAppController.Destroy;
var
  I: Integer;
begin
  if Assigned(FConfigs) then
  begin
    // Free each TConfiguration owned by the map.
    for I := 0 to FConfigs.Count - 1 do
      FConfigs.Data[I].Free;
    FConfigs.Free;
  end;
  FManager.Free;
  FSettings.Free;
  ReleaseLock;
  inherited;
end;

// ---------------------------------------------------------------------------
// Single-instance lock
// ---------------------------------------------------------------------------

function TAppController.AcquireLock: Boolean;
{$IFDEF DARWIN}
var
  FH: Integer;
begin
  // Try to create the lock file exclusively.
  FH := FileCreate(LOCK_FILE);
  if FH < 0 then
  begin
    // File already exists and is locked by another instance.
    Result := False;
    Exit;
  end;
  FLockFile := FH;
  Result := True;
end;
{$ELSE}
begin
  // Windows: CreateMutex (P1-J, not yet implemented).
  Result := True; // fallback: always succeed on non-Mac/Win
end;
{$ENDIF}

procedure TAppController.ReleaseLock;
begin
{$IFDEF DARWIN}
  if FLockFile >= 0 then
  begin
    FileClose(FLockFile);
    DeleteFile(LOCK_FILE);
    FLockFile := -1;
  end;
{$ENDIF}
end;

// ---------------------------------------------------------------------------
// Configuration loading
// ---------------------------------------------------------------------------

function TAppController.GetOrLoadConfig(const AImageSet: string): TConfiguration;
var
  Idx: Integer;
  Cfg: TConfiguration;
  ActionsPath, BehaviorsPath: string;
begin
  Idx := FConfigs.IndexOf(AImageSet);
  if Idx >= 0 then
  begin
    Result := FConfigs.Data[Idx];
    Exit;
  end;

  // Load actions.xml and behaviors.xml.
  ActionsPath   := CONF_DIR + PathDelim + ACTIONS_XML;
  BehaviorsPath := CONF_DIR + PathDelim + BEHAVIORS_XML;

  Cfg := TConfiguration.Create(AImageSet);
  try
    if FileExists(ActionsPath) then
      Cfg.LoadActions(ActionsPath);
    if FileExists(BehaviorsPath) then
      Cfg.LoadBehaviors(BehaviorsPath);
    Cfg.LinkBehaviorActions;
  except
    on E: Exception do
    begin
      FreeAndNil(Cfg);
      raise;
    end;
  end;

  FConfigs.Add(AImageSet, Cfg);
  Result := Cfg;
end;

// ---------------------------------------------------------------------------
// SpawnMascot
// ---------------------------------------------------------------------------

procedure TAppController.SpawnMascot(const AImageSet: string);
var
  Cfg:    TConfiguration;
  Window: TMascotWindow;
  Mascot: TMascot;
  Behavior: TUserBehavior;
begin
  Cfg := GetOrLoadConfig(AImageSet);
  if not Assigned(Cfg) then Exit;

  Window := TPlatformFactory.CreateMascotWindow;
  Mascot := TMascot.Create(AImageSet, FManager, Window, Cfg.BehaviorDefs);

  // Set environment before building the first behavior.
  Mascot.SetEnvironment(FManager.Environment);

  // Place the mascot at the floor (bottom of work area) in the horizontal center.
  if Assigned(FManager.Environment) then
  begin
    Mascot.AnchorX := FManager.Environment.WorkArea.Left +
                      FManager.Environment.WorkArea.Width div 2;
    Mascot.AnchorY := FManager.Environment.WorkArea.Bottom;
  end;

  // Assign the default starting behavior.
  Behavior := Cfg.BuildDefaultBehavior(Mascot);
  if Assigned(Behavior) then
    Mascot.SetBehavior(Behavior);

  // Show the window.
  Window.Show;

  // Register with manager.
  FManager.RequestAdd(Mascot);
end;

// ---------------------------------------------------------------------------
// Run / Shutdown
// ---------------------------------------------------------------------------

procedure TAppController.Run;
var
  I: Integer;
begin
  // Single-instance check.
  if not AcquireLock then
  begin
    ShowMessage('ShimejiPN はすでに起動しています。');
    Application.Terminate;
    Exit;
  end;

  // Initialise the global image cache.
  ImageCache := TImagePairCache.Create;

  // Create the configuration map.
  FConfigs := TConfigMap.Create;
  FConfigs.Sorted := True;

  // Load settings.
  FSettings.Load;

  // Spawn a mascot for each active image set.
  for I := 0 to FSettings.GetActiveImageSetCount - 1 do
    SpawnMascot(FSettings.GetActiveImageSet(I));

  // Register the spawn callback so the manager can create new mascots.
  FManager.SetSpawnCallback(@SpawnMascot);

  // Start the 40ms tick loop.
  FManager.Start;

  FRunning := True;
end;

procedure TAppController.Shutdown;
begin
  FManager.Stop;
  FSettings.Save;
  if Assigned(ImageCache) then
    FreeAndNil(ImageCache);
  ReleaseLock;
  FRunning := False;
end;

end.
