{$mode objfpc}{$H+}
unit uActionStay;

// Stay action: plays the animation once, then finishes.
// When the behavior transitions to itself again, a new action instance is created.
// Mirrors Java Stay.java.

interface

uses
  Classes, SysUtils,
  uActionBase, uAnimation, uTypes, uMascotBase;

type
  TActionStay = class(TActionBase)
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

constructor TActionStay.Create(AAnimations: TAnimationList);
begin
  inherited Create(AAnimations);
  FCurrentAnimation := nil;
end;

procedure TActionStay.Init(AMascot: TMascotBase);
begin
  inherited Init(AMascot);
  FCurrentAnimation := ChooseAnimation;
end;

procedure TActionStay.Tick;
begin
  if not FStarted then Exit;
  Inc(FTickCount);

  // Finish after one full animation cycle.
  if Assigned(FCurrentAnimation) and (FCurrentAnimation.Duration > 0) then
  begin
    if FTickCount >= FCurrentAnimation.Duration then
      FFinished := True;
  end
  else
    FFinished := True; // no valid animation → finish immediately
end;

function TActionStay.IsFinished: Boolean;
begin
  Result := FFinished;
end;

function TActionStay.CurrentAnimation: TAnimation;
begin
  Result := FCurrentAnimation;
end;

end.
