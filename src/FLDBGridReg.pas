{ Registration unit for the FLSuite component palette. }
unit FLDBGridReg;

{$mode objfpc}{$H+}

interface

uses
  Classes, LResources, FLDBGrid;

procedure Register;

implementation

procedure Register;
begin
  RegisterComponents('FLSuite', [TFLDBGrid]);
end;

initialization
  {$I FLDBGrid.lrs}
end.
