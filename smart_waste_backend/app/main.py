from fastapi import Depends, FastAPI
from sqlalchemy import text
from sqlalchemy.orm import Session

from .database import get_db
from .citizens import router as citizens_router
from .reports import router as reports_router
from .collector_routes import router as collector_router

app = FastAPI(title="CleanKampala API", version="0.1.0")
app.include_router(reports_router)
app.include_router(citizens_router)
app.include_router(collector_router)


@app.get("/")
def root():
    return {"app": "CleanKampala API", "status": "running"}


@app.get("/health")
def health(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    postgis = db.execute(text("SELECT PostGIS_Version()")).scalar()
    return {"database": "connected", "postgis": postgis}
