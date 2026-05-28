{$mode objfpc}{$H+}
unit uMascot;

// Core mascot object: holds state, drives the behavior/action/animation chain,
// and updates the mascot window each tick.
// Mirrors Java Mascot.java.

interface

uses
  Classes, SysUtils, Graphics, Controls, Menus, Forms,
  uTypes, uMascotBase, uManagerBase, uBehavior, uActionBase,
  uAnimation, uMascotWindow, uImagePair, uEnvironment, uExprEval;

type
  // Configuration interface for building behaviors (avoids circular dep with uConfiguration).
  TBehaviorBuilderFn = function(const ABehaviorName: string): TUserBehavior of object;

  TMascot = class(TMascotBase)
  private
    FID:          Integer;
    FManager:     TManagerBase;   // weak reference
    FWindow:      TMascotWindow;  // owned
    FBehavior:    TUserBehavior;  // owned (current active behavior)
    FImage:       TMascotImage;   // NOT owned (borrowed from ImageCache)
    FAnimating:   Boolean;
    FPaused:      Boolean;
    FExprEval:    TExprEvaluator; // owned; one BESEN engine per mascot

    // Popup menu
    FPopupMenu:   TPopupMenu;
    FBehaviorBuilderFn: TBehaviorBuilderFn;
    FBehaviorDefMap:    TBehaviorDefMap;  // weak reference

    procedure BuildPopupMenu;
    procedure OnMenuAddOne(Sender: TObject);
    procedure OnMenuGoodbye(Sender: TObject);
    procedure OnMenuReduceToOne(Sender: TObject);
    procedure OnMenuReduceAllToOne(Sender: TObject);
    procedure OnMenuPauseResume(Sender: TObject);
    procedure OnMenuQuitAll(Sender: TObject);

    // Select and display the current animation frame.
    procedure ApplyAnimation;

  public
    constructor Create(const AImageSet: string; AManager: TManagerBase;
                       AWindow: TMascotWindow;
                       AAllBehaviors: TBehaviorDefMap);
    destructor Destroy; override;

    // Assign a new behavior (resets time counter).
    procedure SetBehavior(ABehavior: TUserBehavior);
    // Set to a named behavior from the behavior map.
    procedure SetBehaviorByName(const AName: string);

    // Called by TManager every 40ms: advances behavior/action state.
    procedure Tick;
    // Called after all Tick()s: updates the window position and image.
    procedure Apply;

    // Show right-click context menu at screen coordinates.
    procedure ShowPopupMenu(AScreenX, AScreenY: Integer);

    // Dispose: hide window, remove from manager.
    procedure Dispose;

    property ID:        Integer      read FID;
    property Window:    TMascotWindow read FWindow;
    property Animating: Boolean      read FAnimating;
    property Paused:    Boolean      read FPaused write FPaused;
    property BehaviorDefMap: TBehaviorDefMap write FBehaviorDefMap;

    // TMascotBase abstract overrides.
    function GetTotalCount: Integer; override;
    function GetCount: Integer; override;
    function EvalCondition(const AExpr: string): Boolean; override;
  end;

var
  // Global monotonically-increasing mascot ID counter.
  LastMascotID: Integer = 0;

implementation

// ---------------------------------------------------------------------------
// Constructor / Destructor
// ---------------------------------------------------------------------------

constructor TMascot.Create(const AImageSet: string; AManager: TManagerBase;
                           AWindow: TMascotWindow;
                           AAllBehaviors: TBehaviorDefMap);
begin
  inherited Create;
  Inc(LastMascotID);
  FID           := LastMascotID;
  FImageSet     := AImageSet;
  FManager      := AManager;
  FWindow       := AWindow;
  FBehavior     := nil;
  FImage        := nil;
  FAnimating    := True;
  FPaused       := False;
  FBehaviorDefMap := AAllBehaviors;
  FBehaviorBuilderFn := nil;

  FAnchorX := 100;
  FAnchorY := 100;
  FLookRight := False;
  FTime      := 0;

  // FEnvironment is set by TManager after construction.
  FEnvironment := nil;

  // Create the per-mascot JS evaluator (one BESEN engine per mascot).
  FExprEval := TExprEvaluator.Create(Self);

  BuildPopupMenu;
end;

destructor TMascot.Destroy;
begin
  FExprEval.Free;
  FBehavior.Free;
  FPopupMenu.Free;
  // FWindow is disposed separately via Dispose(); free it here as fallback.
  FWindow.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
// Behavior management
// ---------------------------------------------------------------------------

procedure TMascot.SetBehavior(ABehavior: TUserBehavior);
begin
  FreeAndNil(FBehavior);
  FBehavior := ABehavior;
  FTime := 0;
end;

procedure TMascot.SetBehaviorByName(const AName: string);
var
  Idx: Integer;
  Def: TBehaviorDef;
  NewBehavior: TUserBehavior;
begin
  if not Assigned(FBehaviorDefMap) then Exit;
  Idx := FBehaviorDefMap.IndexOf(AName);
  if Idx < 0 then Exit;
  Def := FBehaviorDefMap.Data[Idx];
  NewBehavior := TUserBehavior.Create(Def, Self, FBehaviorDefMap);
  SetBehavior(NewBehavior);
end;

// ---------------------------------------------------------------------------
// Tick
// ---------------------------------------------------------------------------

procedure TMascot.Tick;
var
  NextDef: TBehaviorDef;
  NextBehavior: TUserBehavior;
begin
  if FPaused or not FAnimating then Exit;
  if not Assigned(FBehavior) then Exit;

  try
    NextDef := FBehavior.Tick;
    if Assigned(NextDef) then
    begin
      // Action finished — transition to the next behavior.
      NextBehavior := TUserBehavior.Create(NextDef, Self, FBehaviorDefMap);
      SetBehavior(NextBehavior);
    end;
  except
    on E: Exception do
    begin
      // Log and become inert rather than crashing.
      FAnimating := False;
    end;
  end;
end;

// ---------------------------------------------------------------------------
// Apply
// ---------------------------------------------------------------------------

procedure TMascot.Apply;
begin
  if not Assigned(FWindow) then Exit;
  ApplyAnimation;
end;

procedure TMascot.ApplyAnimation;
var
  Anim: TAnimation;
  Pose: TPose;
  Pair: TImagePair;
  Img:  TMascotImage;
  WinX, WinY: Integer;
  Action: TActionBase;
begin
  if not Assigned(FBehavior) then Exit;
  if not Assigned(FBehavior.Action) then Exit;
  if not (FBehavior.Action is TActionBase) then Exit;

  Action := TActionBase(FBehavior.Action);
  Anim := Action.CurrentAnimation;

  if not Assigned(Anim) then Exit;
  if Anim.Duration <= 0 then Exit;

  Pose := Anim.GetPoseAt(FTime);
  if not Assigned(Pose) then Exit;
  if Pose.ImageKey = '' then Exit;

  if not Assigned(ImageCache) then Exit;

  // The image key encodes "ImageSet|path" as set by TImagePairCache.GetOrLoad.
  Pair := ImageCache.Find(Pose.ImageKey);

  if not Assigned(Pair) then Exit;

  if FLookRight then
    Img := Pair.Right
  else
    Img := Pair.Left;

  FImage := Img;

  // Top-left of the window = anchor minus image-anchor.
  WinX := FAnchorX - Img.AnchorX;
  WinY := FAnchorY - Img.AnchorY;

  FWindow.SetPosition(WinX, WinY);
  FWindow.SetImage(Img.PNG, Img.Width, Img.Height);
  FWindow.Show;
end;

// ---------------------------------------------------------------------------
// Popup menu
// ---------------------------------------------------------------------------

procedure TMascot.BuildPopupMenu;
var
  Item: TMenuItem;
begin
  FPopupMenu := TPopupMenu.Create(nil);

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := 'もう1匹';
  Item.OnClick := @OnMenuAddOne;
  FPopupMenu.Items.Add(Item);

  FPopupMenu.Items.AddSeparator;

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := '1匹にする';
  Item.OnClick := @OnMenuReduceToOne;
  FPopupMenu.Items.Add(Item);

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := '全員1匹にする';
  Item.OnClick := @OnMenuReduceAllToOne;
  FPopupMenu.Items.Add(Item);

  FPopupMenu.Items.AddSeparator;

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := 'アニメーション一時停止';
  Item.OnClick := @OnMenuPauseResume;
  FPopupMenu.Items.Add(Item);

  FPopupMenu.Items.AddSeparator;

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := 'さようなら';
  Item.OnClick := @OnMenuGoodbye;
  FPopupMenu.Items.Add(Item);

  Item := TMenuItem.Create(FPopupMenu);
  Item.Caption := '全員さようなら';
  Item.OnClick := @OnMenuQuitAll;
  FPopupMenu.Items.Add(Item);
end;

procedure TMascot.ShowPopupMenu(AScreenX, AScreenY: Integer);
begin
  if Assigned(FPopupMenu) then
    FPopupMenu.PopUp(AScreenX, AScreenY);
end;

procedure TMascot.OnMenuAddOne(Sender: TObject);
begin
  // Queue another mascot of the same image set.
  // TManager will call the registered SpawnCallback on the UI thread.
  if Assigned(FManager) then
    FManager.RequestAddByImageSet(FImageSet);
end;

procedure TMascot.OnMenuGoodbye(Sender: TObject);
begin
  Dispose;
end;

procedure TMascot.OnMenuReduceToOne(Sender: TObject);
begin
  if Assigned(FManager) then
    FManager.ReduceToOne(FImageSet);
end;

procedure TMascot.OnMenuReduceAllToOne(Sender: TObject);
begin
  if Assigned(FManager) then
    FManager.ReduceToOne('');
end;

procedure TMascot.OnMenuPauseResume(Sender: TObject);
begin
  if Assigned(FManager) then
    FManager.SetPaused(not FPaused);
end;

procedure TMascot.OnMenuQuitAll(Sender: TObject);
begin
  if Assigned(FManager) then
    FManager.DisposeAll;
end;

// ---------------------------------------------------------------------------
// Dispose
// ---------------------------------------------------------------------------

procedure TMascot.Dispose;
begin
  FWindow.Hide;
  if Assigned(FManager) then
    FManager.RequestRemove(Self);
end;

// ---------------------------------------------------------------------------
// TMascotBase abstract overrides
// ---------------------------------------------------------------------------

function TMascot.GetTotalCount: Integer;
begin
  if Assigned(FManager) then
    Result := FManager.GetTotalCount
  else
    Result := 1;
end;

function TMascot.GetCount: Integer;
begin
  if Assigned(FManager) then
    Result := FManager.GetCountBySet(FImageSet)
  else
    Result := 1;
end;

function TMascot.EvalCondition(const AExpr: string): Boolean;
begin
  if Assigned(FExprEval) then
    Result := FExprEval.EvalBool(AExpr)
  else
    Result := inherited EvalCondition(AExpr);
end;

end.
