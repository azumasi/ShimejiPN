{$mode objfpc}{$H+}
unit uManager;

// TManager: owns all TMascot instances and drives the 40ms tick loop.
// TTickThread: background thread that calls TManager.Tick every 40ms.
// Mirrors Java Manager.java.

interface

uses
  Classes, SysUtils, SyncObjs, fgl,
  uTypes, uMascotBase, uManagerBase, uEnvironment, uPlatformFactory;

type
  TMascotList = specialize TFPGObjectList<TMascotBase>;

  // Forward declaration.
  TManagerImpl = class;

  // Background thread: fires TManager.Tick every TICK_INTERVAL ms.
  TTickThread = class(TThread)
  private
    FManager: TManagerImpl;
  protected
    procedure Execute; override;
  public
    constructor Create(AManager: TManagerImpl);
  end;

  // Concrete TManager implementation.
  TManagerImpl = class(TManagerBase)
  private
    FMascots:          TMascotList;    // owns all mascots
    FAddQueue:         TMascotList;    // pending adds (does NOT own until flushed)
    FRemoveQueue:      TMascotList;    // pending removes (does NOT own)
    FAddImageSetQueue: TStringList;    // image sets to spawn (processed on UI thread)
    FEnvironment:      TEnvironment;   // owned
    FTickThread:       TTickThread;    // owned
    FLock:             TCriticalSection;
    FPaused:           Boolean;
    FRunning:          Boolean;
    FSpawnCallback:    TSpawnMascotProc; // set by TAppController

    // Process add/remove queues under FLock.
    procedure FlushQueues;
    // Called on UI thread via Application.QueueAsyncCall.
    procedure DoApplyAll(Data: PtrInt);
    procedure DoTerminate(Data: PtrInt);

  public
    constructor Create;
    destructor Destroy; override;

    procedure Start;
    procedure Stop;

    // Called by TTickThread on the background thread every 40ms.
    procedure Tick;

    // TManagerBase abstract implementations.
    function GetTotalCount: Integer; override;
    function GetCountBySet(const AImageSet: string): Integer; override;
    procedure RequestAdd(AMascot: TMascotBase); override;
    procedure RequestRemove(AMascot: TMascotBase); override;
    procedure RequestAddByImageSet(const AImageSet: string); override;
    procedure SetBehaviorAll(const AImageSet, ABehaviorName: string); override;
    procedure ReduceToOne(const AImageSet: string); override;
    procedure DisposeAll; override;
    procedure SetPaused(APaused: Boolean); override;
    procedure SetSpawnCallback(ACallback: TSpawnMascotProc); override;

    property Environment: TEnvironment read FEnvironment;
    property Paused: Boolean read FPaused;
  end;

implementation

uses
  uMascot, Forms;

// ---------------------------------------------------------------------------
// TTickThread
// ---------------------------------------------------------------------------

constructor TTickThread.Create(AManager: TManagerImpl);
begin
  inherited Create(True); // created suspended
  FManager := AManager;
  FreeOnTerminate := False;
end;

procedure TTickThread.Execute;
begin
  while not Terminated do
  begin
    Sleep(TICK_INTERVAL);
    if not Terminated then
      FManager.Tick;
  end;
end;

// ---------------------------------------------------------------------------
// TManagerImpl
// ---------------------------------------------------------------------------

constructor TManagerImpl.Create;
begin
  inherited Create;
  FMascots           := TMascotList.Create(True);  // owns mascots
  FAddQueue          := TMascotList.Create(False); // does NOT own
  FRemoveQueue       := TMascotList.Create(False);
  FAddImageSetQueue  := TStringList.Create;
  FLock              := TCriticalSection.Create;
  FEnvironment       := TPlatformFactory.CreateEnvironment;
  FTickThread        := nil;
  FPaused            := False;
  FRunning           := False;
end;

destructor TManagerImpl.Destroy;
begin
  Stop;
  FLock.Free;
  FEnvironment.Free;
  FRemoveQueue.Free;
  FAddQueue.Free;
  FAddImageSetQueue.Free;
  FMascots.Free;   // frees all TMascot objects
  inherited;
end;

procedure TManagerImpl.Start;
begin
  if FRunning then Exit;
  FRunning := True;
  FTickThread := TTickThread.Create(Self);
  FTickThread.Start;
end;

procedure TManagerImpl.Stop;
begin
  if not FRunning then Exit;
  FRunning := False;
  if Assigned(FTickThread) then
  begin
    FTickThread.Terminate;
    FTickThread.WaitFor;
    FreeAndNil(FTickThread);
  end;
end;

// ---------------------------------------------------------------------------
// DoApplyAll — runs on the UI thread via QueueAsyncCall
// ---------------------------------------------------------------------------

procedure TManagerImpl.DoApplyAll(Data: PtrInt);
var
  I:         Integer;
  SpawnSets: TStringList;
begin
  SpawnSets := nil;

  FLock.Acquire;
  try
    for I := 0 to FMascots.Count - 1 do
      TMascot(FMascots[I]).Apply;

    // Drain the image-set spawn queue into a local list so we can call
    // the spawn callback outside the lock (avoids re-entrancy).
    if FAddImageSetQueue.Count > 0 then
    begin
      SpawnSets := TStringList.Create;
      SpawnSets.Assign(FAddImageSetQueue);
      FAddImageSetQueue.Clear;
    end;
  finally
    FLock.Release;
  end;

  // Fire spawn callbacks outside the lock.
  if Assigned(SpawnSets) then
  try
    for I := 0 to SpawnSets.Count - 1 do
      if Assigned(FSpawnCallback) then
        FSpawnCallback(SpawnSets[I]);
  finally
    SpawnSets.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Tick — runs on the background thread
// ---------------------------------------------------------------------------

procedure TManagerImpl.Tick;
var
  I: Integer;
begin
  if FPaused then Exit;

  // Refresh environment info (cursor position, work area, etc.)
  if Assigned(FEnvironment) then
    FEnvironment.Tick;

  // Flush add/remove queues first.
  FLock.Acquire;
  try
    FlushQueues;
  finally
    FLock.Release;
  end;

  // Tick all mascots (state update; no UI calls here).
  FLock.Acquire;
  try
    for I := 0 to FMascots.Count - 1 do
      TMascot(FMascots[I]).Tick;
  finally
    FLock.Release;
  end;

  // Schedule Apply on the UI thread.
  Application.QueueAsyncCall(@DoApplyAll, 0);
end;

// ---------------------------------------------------------------------------
// FlushQueues — must be called under FLock
// ---------------------------------------------------------------------------

procedure TManagerImpl.FlushQueues;
var
  I:   Integer;
  M:   TMascotBase;
begin
  // Remove requested mascots.
  for I := 0 to FRemoveQueue.Count - 1 do
  begin
    M := FRemoveQueue[I];
    FMascots.Remove(M); // TMascotList owns → frees
  end;
  FRemoveQueue.Clear;

  // Add requested mascots.
  for I := 0 to FAddQueue.Count - 1 do
  begin
    FAddQueue[I].SetEnvironment(FEnvironment);
    FMascots.Add(FAddQueue[I]);
  end;
  FAddQueue.Clear;
end;

// ---------------------------------------------------------------------------
// TManagerBase overrides
// ---------------------------------------------------------------------------

function TManagerImpl.GetTotalCount: Integer;
begin
  FLock.Acquire;
  try
    Result := FMascots.Count;
  finally
    FLock.Release;
  end;
end;

function TManagerImpl.GetCountBySet(const AImageSet: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  FLock.Acquire;
  try
    for I := 0 to FMascots.Count - 1 do
      if TMascot(FMascots[I]).ImageSet = AImageSet then
        Inc(Result);
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.RequestAdd(AMascot: TMascotBase);
begin
  if not Assigned(AMascot) then Exit;
  FLock.Acquire;
  try
    FAddQueue.Add(AMascot);
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.RequestRemove(AMascot: TMascotBase);
begin
  FLock.Acquire;
  try
    if FRemoveQueue.IndexOf(AMascot) < 0 then
      FRemoveQueue.Add(AMascot);
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.RequestAddByImageSet(const AImageSet: string);
begin
  FLock.Acquire;
  try
    FAddImageSetQueue.Add(AImageSet);
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.SetSpawnCallback(ACallback: TSpawnMascotProc);
begin
  FSpawnCallback := ACallback;
end;

procedure TManagerImpl.SetBehaviorAll(const AImageSet, ABehaviorName: string);
var
  I: Integer;
begin
  FLock.Acquire;
  try
    for I := 0 to FMascots.Count - 1 do
      if (AImageSet = '') or (TMascot(FMascots[I]).ImageSet = AImageSet) then
        TMascot(FMascots[I]).SetBehaviorByName(ABehaviorName);
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.ReduceToOne(const AImageSet: string);
var
  I:          Integer;
  FoundFirst: Boolean;
begin
  FLock.Acquire;
  try
    FoundFirst := False;
    for I := FMascots.Count - 1 downto 0 do
    begin
      if (AImageSet = '') or (TMascot(FMascots[I]).ImageSet = AImageSet) then
      begin
        if not FoundFirst then
          FoundFirst := True
        else
        begin
          if FRemoveQueue.IndexOf(FMascots[I]) < 0 then
            FRemoveQueue.Add(FMascots[I]);
        end;
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TManagerImpl.DoTerminate(Data: PtrInt);
begin
  Application.Terminate;
end;

procedure TManagerImpl.DisposeAll;
begin
  Application.QueueAsyncCall(@DoTerminate, 0);
end;

procedure TManagerImpl.SetPaused(APaused: Boolean);
var
  I: Integer;
begin
  FPaused := APaused;
  FLock.Acquire;
  try
    for I := 0 to FMascots.Count - 1 do
      TMascot(FMascots[I]).Paused := APaused;
  finally
    FLock.Release;
  end;
end;

end.
