from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from .database import get_db
from .models import CitizenDevice
from .schemas import CitizenSessionOut
from .security import hash_citizen_token, issue_citizen_token

router = APIRouter(prefix="/v1/citizen", tags=["citizen"])


@router.post("/session", response_model=CitizenSessionOut, status_code=status.HTTP_201_CREATED)
def create_citizen_session(db: Session = Depends(get_db)) -> CitizenSessionOut:
    token = issue_citizen_token()
    db.add(CitizenDevice(token_hash=hash_citizen_token(token)))
    db.commit()
    return CitizenSessionOut(citizen_token=token)
