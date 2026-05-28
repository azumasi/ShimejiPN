{$mode objfpc}{$H+}
unit uManagerBase;

// Abstract manager interface used by TMascot to call back into TManager.
// Avoids a circular unit dependency between uMascot and uManager.

interface

uses
  Classes, SysUtils,
  uMascotBase;

type
  // Callback invoked on the UI thread to spawn a new mascot of a given image set.
  TSpawnMascotProc = procedure(const AImageSet: string) of object;

  TManagerBase = class abstract
  public
    // Total number of alive mascots.
    function GetTotalCount: Integer; virtual; abstract;
    // Number of alive mascots in the given image set.
    function GetCountBySet(const AImageSet: string): Integer; virtual; abstract;
    // Schedule a mascot to be added on the next tick.
    procedure RequestAdd(AMascot: TMascotBase); virtual; abstract;
    // Schedule a mascot to be removed on the next tick.
    procedure RequestRemove(AMascot: TMascotBase); virtual; abstract;
    // Queue an image-set name; TManager spawns a new mascot via the
    // registered SpawnCallback on the next UI-thread Apply cycle.
    procedure RequestAddByImageSet(const AImageSet: string); virtual; abstract;
    // Set all mascots in an image set to a specific named behavior.
    procedure SetBehaviorAll(const AImageSet, ABehaviorName: string); virtual; abstract;
    // Remove all but one mascot of the given image set.
    procedure ReduceToOne(const AImageSet: string); virtual; abstract;
    // Remove all mascots.
    procedure DisposeAll; virtual; abstract;
    // Pause or resume all mascots.
    procedure SetPaused(APaused: Boolean); virtual; abstract;
    // Register the callback that creates new mascots (set by TAppController).
    procedure SetSpawnCallback(ACallback: TSpawnMascotProc); virtual; abstract;
  end;

implementation

end.
