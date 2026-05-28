{$mode objfpc}{$H+}
unit uActionMove;

// Move action: walks the mascot horizontally for one animation cycle.
// Reverses direction when hitting a wall (keeps same behavior, new action instance).
// Mirrors Java Move.java.

interface

uses
  Classes, SysUtils,
  uActionBase, uAnimation, uTypes, uMascotBase, uEnvironment;

type
  TActionMove = class(TActionBase)
  private
    FCurrentAnimation: TAnimation;
  public
    constructor Create(AAnimations: TAnimationList); reintroduce;
    procedure Init(AMascot: TMascotBase); override;
    procedure Tick; override;
    function IsFinished: Boolean; override;
    function CurrentAnimation: TAnimation; override;
  end;

implementation

constructor TActionMove.Create(AAnimations: TAnimationList);
begin
  inherited Create(AAnimations);
  FCurrentAnimation := nil;
end;

procedure TActionMove.Init(AMascot: TMascotBase);
begin
  inherited Init(AMascot);
  FCurrentAnimation := ChooseAnimation;
end;

procedure TActionMove.Tick;
var
  Pose: TPose;
  NewX, NewY: Integer;
  Env: TEnvironment;
  DX: Integer;
begin
  if not FStarted then Exit;
  Inc(FTickCount);

  if not Assigned(FCurrentAnimation) or (FCurrentAnimation.Duration <= 0) then
  begin
    FFinished := True;
    Exit;
  end;

  // Finish after one full animation cycle.
  if FTickCount >= FCurrentAnimation.Duration then
  begin
    FFinished := True;
    Exit;
  end;

  Pose := FCurrentAnimation.GetPoseAt(FTickCount - 1);
  if not Assigned(Pose) then Exit;

  Env := FMascot.Environment;
  if not Assigned(Env) then Exit;

  // Mirror DX when looking right (original facing is left-facing in the XML).
  if FMascot.LookRight then
    DX := -Pose.DX
  else
    DX := Pose.DX;

  NewX := FMascot.AnchorX + DX;
  NewY := FMascot.AnchorY + Pose.DY;

  // Wall collision: flip direction without ending the action.
  if (NewX <= Env.WorkArea.Left) or (NewX >= Env.WorkArea.Right) then
  begin
    FMascot.FlipDirection;
    NewX := FMascot.AnchorX - DX; // step back
  end;

  // Floor constraint.
  if NewY > Env.WorkArea.Bottom then
    NewY := Env.WorkArea.Bottom;

  FMascot.AnchorX := NewX;
  FMascot.AnchorY := NewY;
end;

function TActionMove.IsFinished: Boolean;
begin
  Result := FFinished;
end;

function TActionMove.CurrentAnimation: TAnimation;
begin
  Result := FCurrentAnimation;
end;

end.
