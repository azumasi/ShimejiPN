{$mode objfpc}{$H+}
unit uActionDef;

// Action definition: static data parsed from actions.xml.
// TActionDef is shared across mascots; it creates fresh TActionBase instances.
// Mirrors Java Configuration.buildAction() + ActionBuilder pattern.

interface

uses
  Classes, SysUtils, fgl,
  uActionBase, uAnimation, uTypes;

type
  // The border constraint type for an action.
  TBorderType = (btNone, btFloor, btCeiling, btWall);

  // Static action definition: shared, immutable after parse.
  TActionDef = class
  private
    FName:               string;
    FTypeName:           string;     // "Stay", "Move", "Fall", "Animate", "Embedded", etc.
    FBorderType:         TBorderType;
    FAnimations:         TAnimationList; // owned
    FActionRefs:         TStringList;   // ActionReference names for Sequence type (owned)
    FResolvedAnimations: TAnimationList; // NOT owned; borrowed from referenced action
    FDuration:           Integer;    // -1 = unlimited, >0 = tick limit
    // Extra numeric params (for Jump, etc.)
    FVelocityX:          Integer;
    FVelocityY:          Integer;
    FGravity:            Integer;
  public
    constructor Create(const AName, ATypeName: string; ABorderType: TBorderType;
                       ADuration: Integer = -1);
    destructor Destroy; override;
    procedure AddAnimation(AAnimation: TAnimation);
    procedure AddActionRef(const AName: string);

    // Create a fresh TActionBase instance of the appropriate type.
    // Caller becomes owner of the returned object.
    function CreateAction: TActionBase;

    property Name:               string         read FName;
    property TypeName:           string         read FTypeName;
    property BorderType:         TBorderType    read FBorderType;
    property Animations:         TAnimationList read FAnimations;
    property ActionRefs:         TStringList    read FActionRefs;
    property ResolvedAnimations: TAnimationList write FResolvedAnimations;
    property Duration:           Integer        read FDuration write FDuration;
    property VelocityX:          Integer        read FVelocityX write FVelocityX;
    property VelocityY:          Integer        read FVelocityY write FVelocityY;
    property Gravity:            Integer        read FGravity   write FGravity;
  end;

  TActionDefMap = specialize TFPGMap<string, TActionDef>;

function ParseBorderType(const S: string): TBorderType;

implementation

uses
  uActionStay, uActionMove, uActionFall, uActionAnimate;

constructor TActionDef.Create(const AName, ATypeName: string; ABorderType: TBorderType;
                              ADuration: Integer);
begin
  inherited Create;
  FName               := AName;
  FTypeName           := ATypeName;
  FBorderType         := ABorderType;
  FDuration           := ADuration;
  FAnimations         := TAnimationList.Create(True); // owns animations
  FActionRefs         := TStringList.Create;
  FResolvedAnimations := nil;
  FVelocityX          := 0;
  FVelocityY          := 0;
  FGravity            := 2;
end;

destructor TActionDef.Destroy;
begin
  FAnimations.Free;
  FActionRefs.Free;
  // FResolvedAnimations NOT freed: it points to another TActionDef's list
  inherited;
end;

procedure TActionDef.AddAnimation(AAnimation: TAnimation);
begin
  FAnimations.Add(AAnimation);
end;

procedure TActionDef.AddActionRef(const AName: string);
begin
  FActionRefs.Add(AName);
end;

function TActionDef.CreateAction: TActionBase;
var
  TypeLC:      string;
  EffectAnims: TAnimationList;
begin
  TypeLC := LowerCase(FTypeName);

  // For Sequence (and unknown) types with no direct animations, use the
  // animations resolved from the first referenced sub-action.
  EffectAnims := FAnimations;
  if (FAnimations.Count = 0) and Assigned(FResolvedAnimations) then
    EffectAnims := FResolvedAnimations;

  if TypeLC = 'stay' then
    Result := TActionStay.Create(EffectAnims)
  else if TypeLC = 'move' then
    Result := TActionMove.Create(EffectAnims)
  else if TypeLC = 'fall' then
    Result := TActionFall.Create(EffectAnims)
  else if TypeLC = 'animate' then
    Result := TActionAnimate.Create(EffectAnims)
  else
    // Unknown/Sequence type: default to Stay using effective animations.
    Result := TActionStay.Create(EffectAnims);
end;

function ParseBorderType(const S: string): TBorderType;
var
  LC: string;
begin
  LC := LowerCase(S);
  if LC = 'floor' then
    Result := btFloor
  else if LC = 'ceiling' then
    Result := btCeiling
  else if LC = 'wall' then
    Result := btWall
  else
    Result := btNone;
end;

end.
